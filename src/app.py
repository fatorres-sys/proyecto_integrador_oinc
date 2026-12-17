from flask import Flask, render_template, request, redirect, url_for, flash, session, send_file
from flask_mysqldb import MySQL
from werkzeug.security import check_password_hash
from flask_wtf import CSRFProtect 
from config import config

import json
import pandas as pd
from io import BytesIO


app = Flask(__name__)
app.config.from_object(config['development'])

# --- SOLUCIÓN PARA CARACTERES (Tildes y Ñ) ---
app.config['MYSQL_CUSTOM_OPTIONS'] = {"charset": "utf8mb4"}

# Inicializar Base de Datos y Protección CSRF
mysql = MySQL(app)
csrf = CSRFProtect(app) 

# Guarda en la tabla auditoria quién hizo el cambio y qué cambió.
# No hace commit: se confirma junto con la operación principal.
def registrar_auditoria(cursor, accion, numero_lote, antes=None, despues=None):
    cursor.execute("""
        INSERT INTO auditoria (id_usuario, accion, nombre_tabla, id_registro, datos_antiguos, datos_nuevos)
        VALUES (%s, %s, 'lotes', %s, %s, %s)
    """, (session['user_id'], accion, numero_lote,
          json.dumps(antes, default=str, ensure_ascii=False) if antes else None,
          json.dumps(despues, default=str, ensure_ascii=False) if despues else None))

# Datos del lote que se comparan en la auditoría
def datos_lote(cursor, numero_lote):
    cursor.execute("""
        SELECT propietario, granja, fecha_ingreso, cantidad_cerdos, peso_lote
        FROM lotes WHERE numero_lote = %s
    """, (numero_lote,))
    fila = cursor.fetchone()
    if fila is None:
        return None
    return dict(zip(('propietario', 'granja', 'fecha_ingreso', 'cantidad_cerdos', 'peso_lote'), fila))

@app.route('/')
def index():
    return redirect(url_for('login'))

@app.route('/login', methods=['GET', 'POST'])
def login():
    if request.method == 'POST':
        email = request.form.get('username')
        password = request.form.get('password')
        
        cursor = mysql.connection.cursor()
        sql = "SELECT id, correo_electronico, hash_password, nombre_completo, id_rol FROM usuarios WHERE correo_electronico = %s"
        cursor.execute(sql, (email,))
        user_data = cursor.fetchone()

        if user_data:
            hash_db = user_data[2].strip()
            
            # La contraseña solo es válida si coincide con el hash guardado
            if check_password_hash(hash_db, password):
                session['user_id'] = user_data[0]
                session['nombre'] = user_data[3]
                session['rol'] = user_data[4]
                return redirect(url_for('lotes'))
            else:
                flash("Contraseña incorrecta...")
        else:
            flash("El correo electrónico no está registrado...")
            
    return render_template('auth/login.html')

@app.route('/lotes')
def lotes():
    if 'user_id' in session:
        buscar = (request.args.get('buscar') or '').strip()
        try:
            cursor = mysql.connection.cursor()
            query = """
                SELECT numero_lote, propietario, granja, fecha_ingreso, 
                       hora_ingreso, cantidad_cerdos, peso_lote, 
                       placa_vehiculo, nombre_conductor, observaciones 
                FROM lotes 
                WHERE numero_lote LIKE %s OR propietario LIKE %s OR granja LIKE %s
                ORDER BY fecha_ingreso DESC
            """
            patron = f"%{buscar}%"
            cursor.execute(query, (patron, patron, patron))
            lista_lotes = cursor.fetchall()
            return render_template('auth/lotes.html', lotes_data=lista_lotes, buscar=buscar)
            
        except Exception as e:
            print(f"Error al consultar lotes: {e}")
            flash("No se pudieron cargar los datos de los lotes.")
            return render_template('auth/lotes.html', lotes_data=[], buscar=buscar)
            
    return redirect(url_for('login'))

# --- RUTA PARA OPCIONES EN CONSTRUCCIÓN (Soluciona el BuildError) ---
@app.route('/mantenimiento')
def mantenimiento():
    if 'user_id' in session:
        return render_template('error_mantenimiento.html')
    return redirect(url_for('login'))

# Ruta híbrida: /crear_lote (nuevo) y /editar_lote/<id> (edición)
@app.route('/crear_lote', defaults={'id': None}, methods=['GET', 'POST'])
@app.route('/editar_lote/<int:id>', methods=['GET', 'POST'])
def crear_lote(id):
    if 'user_id' not in session:
        return redirect(url_for('login'))

    # Permisos: crear lo hacen Administrador (1) y Jefe de Planta (2); editar solo el Administrador
    if id is None and session.get('rol') not in (1, 2):
        flash("No tiene permisos para registrar lotes.")
        return redirect(url_for('lotes'))
    if id is not None and session.get('rol') != 1:
        flash("Solo el Administrador puede editar lotes.")
        return redirect(url_for('lotes'))

    cursor = mysql.connection.cursor()

    if request.method == 'POST':
        numero_lote = request.form.get('numero_lote') if id is None else id
        propietario = request.form.get('propietario')
        granja = request.form.get('granja')
        fecha_ingreso = request.form.get('fecha_ingreso')
        hora_ingreso = request.form.get('hora_ingreso') or None
        cantidad_cerdos = request.form.get('cantidad_cerdos')
        peso_lote = request.form.get('peso_lote') or None
        placa_vehiculo = request.form.get('placa_vehiculo') or None
        nombre_conductor = request.form.get('nombre_conductor') or None
        observaciones = request.form.get('observaciones') or None

        try:
            if id is None:
                cursor.execute("""
                    INSERT INTO lotes (numero_lote, propietario, granja, fecha_ingreso,
                                       hora_ingreso, cantidad_cerdos, peso_lote,
                                       placa_vehiculo, nombre_conductor, observaciones, id_usuario)
                    VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
                """, (numero_lote, propietario, granja, fecha_ingreso, hora_ingreso,
                      cantidad_cerdos, peso_lote, placa_vehiculo, nombre_conductor,
                      observaciones, session['user_id']))
                registrar_auditoria(cursor, 'INSERT', numero_lote, despues=datos_lote(cursor, numero_lote))
                flash("Lote registrado correctamente.")
            else:
                antes = datos_lote(cursor, id)
                cursor.execute("""
                    UPDATE lotes
                    SET propietario = %s, granja = %s, fecha_ingreso = %s, hora_ingreso = %s,
                        cantidad_cerdos = %s, peso_lote = %s, placa_vehiculo = %s,
                        nombre_conductor = %s, observaciones = %s
                    WHERE numero_lote = %s
                """, (propietario, granja, fecha_ingreso, hora_ingreso, cantidad_cerdos,
                      peso_lote, placa_vehiculo, nombre_conductor, observaciones, id))
                registrar_auditoria(cursor, 'UPDATE', id, antes=antes, despues=datos_lote(cursor, id))
                flash("Lote actualizado correctamente.")
            mysql.connection.commit()
            return redirect(url_for('lotes'))
        except Exception as e:
            mysql.connection.rollback()
            print(f"Error al guardar el lote: {e}")
            if id is None:
                flash("No se pudo guardar el lote. Verifique que el número de lote no exista ya.")
            else:
                flash("No se pudo actualizar el lote.")
            return redirect(url_for('crear_lote') if id is None else url_for('crear_lote', id=id))

    # GET: si viene por "Editar", cargamos los datos del lote
    lote_seleccionado = None
    if id is not None:
        cursor.execute("SELECT * FROM lotes WHERE numero_lote = %s", (id,))
        fila = cursor.fetchone()
        if fila is None:
            flash("El lote solicitado no existe.")
            return redirect(url_for('lotes'))
        fila = list(fila)
        # La hora llega como timedelta; el campo type="time" necesita HH:MM
        if fila[4] is not None:
            total = int(fila[4].total_seconds())
            fila[4] = "%02d:%02d" % (total // 3600, (total % 3600) // 60)
        lote_seleccionado = fila

    return render_template('auth/crear_lote.html', lote=lote_seleccionado)

# Eliminar: solo por POST (lleva token CSRF) y solo el Administrador
@app.route('/eliminar_lote/<int:id>', methods=['POST'])
def eliminar_lote(id):
    if 'user_id' not in session:
        return redirect(url_for('login'))
    if session.get('rol') != 1:
        flash("Solo el Administrador puede eliminar lotes.")
        return redirect(url_for('lotes'))

    cursor = mysql.connection.cursor()
    antes = datos_lote(cursor, id)
    if antes is None:
        flash("El lote solicitado no existe.")
        return redirect(url_for('lotes'))
    try:
        cursor.execute("DELETE FROM lotes WHERE numero_lote = %s", (id,))
        registrar_auditoria(cursor, 'DELETE', id, antes=antes)
        mysql.connection.commit()
        flash("Lote eliminado correctamente.")
    except Exception as e:
        mysql.connection.rollback()
        print(f"Error al eliminar el lote: {e}")
        # 1451: otra tabla (canales, remisiones...) depende de este lote
        if e.args and e.args[0] == 1451:
            flash("No se puede eliminar: el lote ya tiene registros asociados y se perdería la trazabilidad.")
        else:
            flash("No se pudo eliminar el lote.")
    return redirect(url_for('lotes'))

@app.route('/exportar_lotes')
def exportar_lotes():
    if 'user_id' in session:
        cursor = mysql.connection.cursor()
        query = """
            SELECT numero_lote, propietario, granja, fecha_ingreso, 
                   hora_ingreso, cantidad_cerdos, peso_lote, 
                   placa_vehiculo, nombre_conductor, observaciones 
            FROM lotes 
            ORDER BY fecha_ingreso DESC
        """
        cursor.execute(query)
        datos = cursor.fetchall()

        # Definir los nombres de las columnas para el Excel
        columnas = [
            'Número Lote', 'Propietario', 'Granja', 'Fecha Ingreso', 
            'Hora', 'Cant. Cerdos', 'Peso (kg)', 'Placa', 'Conductor', 'Observaciones'
        ]

        # Crear un DataFrame (tabla lógica) con Pandas
        df = pd.DataFrame(datos, columns=columnas)

        # Crear el archivo en memoria para no llenar el disco del servidor
        output = BytesIO()
        with pd.ExcelWriter(output, engine='openpyxl') as writer:
            df.to_excel(writer, index=False, sheet_name='Lotes_OINC')
        
        output.seek(0)

        # Enviar el archivo al navegador
        return send_file(
            output, 
            mimetype="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
            as_attachment=True, 
            download_name="Reporte_Lotes_OINC.xlsx"
        )
        
    return redirect(url_for('login'))

@app.route('/logout')
def logout():
    session.clear()
    return redirect(url_for('login'))

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5000, debug=True)
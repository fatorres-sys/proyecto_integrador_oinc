import os
import matplotlib.pyplot as plt
import numpy as np


# ==============================================================================
# MÓDULO 1: GESTIÓN DE NÓMINA (Archivos, Context Managers y Excepciones)
# ==============================================================================
def solicitar_flotante_positivo(mensaje):
    """Solicita un valor numérico flotante positivo con control de excepciones."""
    while True:
        try:
            valor = float(input(mensaje))
            if valor < 0:
                print(" Error: El valor no puede ser negativo. Intente de nuevo.")
                continue
            return valor
        except ValueError:
            print(
                " Error: Entrada inválida. Ingrese un número válido (ej. 1500000 o 25.5)."
            )


def generar_desprendible_pago():
    """Captura datos, calcula el sueldo neto, guarda y lee el desprendible usando 'with'."""
    print("\n" + "=" * 50)
    print("      MÓDULO 1: GENERACIÓN DE DESPRENDIBLE DE PAGO")
    print("=" * 50)

    nombre = input("Ingrese el nombre del empleado: ").strip()
    while not nombre:
        print(" Error: El nombre no puede estar vacío.")
        nombre = input("Ingrese el nombre del empleado: ").strip()

    salario_base = solicitar_flotante_positivo(
        "Ingrese el salario base ($): "
    )
    horas_extras = solicitar_flotante_positivo(
        "Ingrese el valor de horas extras ($): "
    )
    bonificaciones = solicitar_flotante_positivo(
        "Ingrese el valor de bonificaciones ($): "
    )
    deducciones = solicitar_flotante_positivo(
        "Ingrese el valor de deducciones ($): "
    )

    # Cálculo del salario neto
    salario_neto = salario_base + horas_extras + bonificaciones - deducciones
    nombre_archivo = f"desprendible_{nombre.replace(' ', '_').lower()}.txt"

    # Escritura con Gestor de Contexto (WITH)
    try:
        with open(nombre_archivo, "w", encoding="utf-8") as archivo:
            archivo.write("==============================================\n")
            archivo.write("            DESPRENDIBLE DE PAGO              \n")
            archivo.write("==============================================\n")
            archivo.write(f"Empleado:        {nombre}\n")
            archivo.write(f"Salario Base:    ${salario_base:,.2f}\n")
            archivo.write(f"Horas Extras:    ${horas_extras:,.2f}\n")
            archivo.write(f"Bonificaciones:  ${bonificaciones:,.2f}\n")
            archivo.write(f"Deducciones:     -${deducciones:,.2f}\n")
            archivo.write("----------------------------------------------\n")
            archivo.write(f"SALARIO NETO:    ${salario_neto:,.2f}\n")
            archivo.write("==============================================\n")
        print(
            f"\n Desprendible generado y guardado con éxito en '{nombre_archivo}'."
        )
    except IOError as e:
        print(f" Error al escribir el archivo: {e}")
        return

    # Lectura y confirmación en pantalla utilizando Gestor de Contexto (WITH)
    print("\n--- LECTURA DEL ARCHIVO DESDE DISCO ---")
    try:
        with open(nombre_archivo, "r", encoding="utf-8") as archivo:
            contenido = archivo.read()
            print(contenido)
    except IOError as e:
        print(f" Error al leer el archivo: {e}")


# ==============================================================================
# MÓDULO 2: PLANEACIÓN Y ANÁLISIS CUANTITATIVO CON NUMPY
# ==============================================================================
def analisis_cuantitativo_nomina():
    """Modelo matricial con NumPy para analizar costos de nómina por departamentos y meses."""
    print("\n" + "=" * 50)
    print(" MÓDULO 2: ANÁLISIS CUANTITATIVO DE NÓMINA (NUMPY)")
    print("=" * 50)

    # Matriz 2D: Filas = Departamentos, Columnas = Meses (Ene, Feb, Mar, Abr, May, Jun)
    departamentos = ["Operaciones", "Ventas", "Tecnología", "Administración"]
    meses = ["Ene", "Feb", "Mar", "Abr", "May", "Jun"]

    # Datos simulados en COP (pesos colombianos)
    datos_nomina = np.array(
        [
            [45000000, 47000000, 46000000, 48000000, 52000000, 50000000],  # Op
            [30000000, 32000000, 35000000, 31000000, 38000000, 40000000],  # Ven
            [25000000, 25000000, 26000000, 27000000, 28000000, 29000000],  # Tec
            [15000000, 15000000, 15500000, 15000000, 16000000, 16000000],  # Adm
        ]
    )

    # Operaciones analíticas avanzadas
    total_por_depto = np.sum(datos_nomina, axis=1)
    promedio_mensual_depto = np.mean(datos_nomina, axis=1)
    total_mensual_empresa = np.sum(datos_nomina, axis=0)
    max_gasto_depto = np.max(datos_nomina, axis=1)
    min_gasto_depto = np.min(datos_nomina, axis=1)
    desviacion_std = np.std(datos_nomina, axis=1)

    # Impresión estructurada de resultados cuantitativos
    print("\nResultados del Análisis Estadístico por Departamento:")
    for i, depto in enumerate(departamentos):
        print(f"\n Departamento: {depto}")
        print(f"  • Total acumulado (Semestre): ${total_por_depto[i]:,.2f}")
        print(f"  • Promedio mensual:           ${promedio_mensual_depto[i]:,.2f}")
        print(f"  • Pico máximo mensual:        ${max_gasto_depto[i]:,.2f}")
        print(f"  • Mínimo mensual:             ${min_gasto_depto[i]:,.2f}")
        print(f"  • Desviación estándar:        ${desviacion_std[i]:,.2f}")

    print("\n--------------------------------------------------")
    print(
        f" Gasto total de nómina corporativa (Semestre): ${np.sum(datos_nomina):,.2f}"
    )
    print("--------------------------------------------------")

    return departamentos, meses, datos_nomina, total_mensual_empresa


# ==============================================================================
# MÓDULO 3: VISUALIZACIÓN DE DATOS Y TOMA DE DECISIONES (MATPLOTLIB)
# ==============================================================================
def visualizacion_proceso(departamentos, meses, datos_nomina, total_mensual):
    """Genera gráficos gerenciales para evaluación estratégica y toma de decisiones."""
    print("\n" + "=" * 50)
    print("  MÓDULO 3: VISUALIZACIÓN GRÁFICA PARA TOMA DE DECISIONES")
    print("=" * 50)

    fig, axes = plt.subplots(1, 2, figsize=(14, 6))

    # Gráfico 1: Tendencia mensual por departamento
    for i, depto in enumerate(departamentos):
        axes[0].plot(
            meses,
            datos_nomina[i] / 1e6,
            marker="o",
            linewidth=2,
            label=depto,
        )

    axes[0].set_title(
        "Evolución del Costo de Nómina por Departamento (Millones COP)",
        fontsize=11,
        fontweight="bold",
    )
    axes[0].set_xlabel("Meses")
    axes[0].set_ylabel("Costo (Millones $)")
    axes[0].grid(True, linestyle="--", alpha=0.6)
    axes[0].legend()

    # Gráfico 2: Nómina acumulada total mensual de la empresa
    axes[1].bar(
        meses,
        total_mensual / 1e6,
        color="#2b5c8f",
        edgecolor="black",
        alpha=0.8,
    )
    axes[1].set_title(
        "Costo Total Mensual de Nómina Corporativa (Millones COP)",
        fontsize=11,
        fontweight="bold",
    )
    axes[1].set_xlabel("Meses")
    axes[1].set_ylabel("Costo Total (Millones $)")
    axes[1].grid(axis="y", linestyle="--", alpha=0.6)

    # Ajuste de layout y visualización
    plt.tight_layout()
    print(" Generando gráfica gerencial en pantalla...")
    plt.show()


# ==============================================================================
# PROGRAMA PRINCIPAL (PUNTO DE ENTRADA)
# ==============================================================================
def main():
    """Ejecución secuencial de la aplicación integrada."""
    print("\n SITEMA INTEGRADO DE LOGÍSTICA DE NÓMINA Y ANÁLISIS DE PROCESOS")

    # Módulo 1
    generar_desprendible_pago()

    # Módulo 2
    deptos, meses, matriz_nomina, total_mensual = (
        analisis_cuantitativo_nomina()
    )

    # Módulo 3
    visualizacion_proceso(deptos, meses, matriz_nomina, total_mensual)


if __name__ == "__main__":
    main()
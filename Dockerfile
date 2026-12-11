# 1. Usar una imagen de Python liviana
FROM python:3.11-slim

# 2. Configurar el directorio de trabajo dentro del contenedor
WORKDIR /app

# 3. Instalar dependencias del sistema necesarias para MySQL
RUN apt-get update && apt-get install -y \
    gcc \
    default-libmysqlclient-dev \
    pkg-config \
    && rm -rf /var/lib/apt/lists/*

# 4. Copiar el archivo de requerimientos
COPY requirements.txt .

# 5. Actualizar pip e instalar librerías (Combinado para que sea más rápido)
RUN pip install --upgrade pip && \
    pip install --no-cache-dir -r requirements.txt

# 6. Copiar todo el contenido de la carpeta src al contenedor
COPY . .

# 7. Exponer el puerto que usará Flask
EXPOSE 5000

# 8. Comando para arrancar la aplicación
CMD ["python", "src/app.py"]
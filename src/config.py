import os

class Config:
    # Estas variables leen lo que pusiste en el entorno de Docker
    SECRET_KEY = os.getenv('SECRET_KEY', '6f92a4e28c7b4d1a5e3f9a2b8c4d7e1f9a0b3c6d5e8f2a1b9c4d7e2f1a0b3c5')
    
    # El HOST debe ser 'db' porque así se llama el servicio en tu YAML
    MYSQL_HOST = os.getenv('MYSQL_HOST', 'db') 
    MYSQL_USER = os.getenv('MYSQL_USER', 'root')
    MYSQL_PASSWORD = os.getenv('MYSQL_PASSWORD', 'rootpassword')
    MYSQL_DB = os.getenv('MYSQL_DB', 'oinc_db')

# Diccionario para facilitar la carga en app.py
config = {
    'development': Config
}
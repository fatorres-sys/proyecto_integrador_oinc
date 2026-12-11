-- ===========================================
-- SECCIÓN 1: ESTRUCTURA DE LA BASE DE DATOS
-- ===========================================

-- Tabla de Roles
CREATE TABLE IF NOT EXISTS roles (
    id INT AUTO_INCREMENT PRIMARY KEY,
    nombre_rol VARCHAR(50) UNIQUE NOT NULL, -- 'admin', 'Jefe de Planta', 'Veterinario'
    descripcion VARCHAR(255)
);

-- Tabla de Usuarios
CREATE TABLE IF NOT EXISTS usuarios (
    id INT AUTO_INCREMENT PRIMARY KEY,
    correo_electronico VARCHAR(100) UNIQUE NOT NULL,
    hash_password VARCHAR(255) NOT NULL, -- Cambiado de 'contraseña' a 'password'
    nombre_completo VARCHAR(100) NOT NULL,
    id_rol INT,
    fecha_creacion TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL,
    fecha_actualizacion TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL,
    FOREIGN KEY (id_rol) REFERENCES roles(id)
);

-- Tabla de Lotes (para ingreso de cerdos)
CREATE TABLE IF NOT EXISTS lotes (
    numero_lote BIGINT PRIMARY KEY, -- PK numérica: Compuesto añomes + 4 dígitos (ej: 2026040001)
    propietario VARCHAR(200), -- Nombre del propietario del lote
    granja VARCHAR(200), -- Nombre de la granja de origen
    fecha_ingreso DATE NOT NULL,
    hora_ingreso TIME, -- Hora y minutos de ingreso
    cantidad_cerdos INT NOT NULL,
    peso_lote DECIMAL(10,2), -- en kg
    placa_vehiculo VARCHAR(6),
    nombre_conductor VARCHAR(200),
    observaciones TEXT,
    id_usuario INT, -- Quién registró el lote
    fecha_creacion TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL,
    FOREIGN KEY (id_usuario) REFERENCES usuarios(id)
);

-- Tabla de Auditoría
CREATE TABLE IF NOT EXISTS auditoria (
    id INT AUTO_INCREMENT PRIMARY KEY,
    id_usuario INT, -- Foreign key a usuarios.id
    accion VARCHAR(50), -- 'INSERT', 'UPDATE', 'DELETE'
    nombre_tabla VARCHAR(50),
    id_registro BIGINT, -- ID del registro afectado
    datos_antiguos JSON, -- Datos antiguos en JSON
    datos_nuevos JSON, -- Datos nuevos en JSON
    fecha_creacion TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL,
    FOREIGN KEY (id_usuario) REFERENCES usuarios(id)
);

-- ===========================================
-- SECCIÓN 2: REGISTROS DE EJEMPLO
-- ===========================================

-- Roles de ejemplo
INSERT IGNORE INTO roles (id, nombre_rol, descripcion) VALUES
(1, 'admin', 'Administrador del sistema'),
(2, 'Jefe de Planta', 'Supervisor de operaciones'),
(3, 'Veterinario', 'Profesional veterinario');

-- Usuarios de ejemplo (usando id_rol)
-- Usuarios con HASHES REALES (Contraseña para todos: admin123)
-- Generados con pbkdf2:sha256 (el estándar de Flask/Werkzeug)
INSERT INTO usuarios (correo_electronico, hash_password, nombre_completo, id_rol) VALUES
('admin@oinc.com', 'pbkdf2:sha256:260000$fiRyeVmApEki8uvm$40d93cdea3f941010f3eedfafd228db15c41810ce625a691ff8cb2491300b010', 'Fabio Torres', 1), -- id_rol 1 = admin
('user1@test.com', 'pbkdf2:sha256:260000$fiRyeVmApEki8uvm$40d93cdea3f941010f3eedfafd228db15c41810ce625a691ff8cb2491300b010', 'Antonio Pastrana', 2), -- id_rol 2 = Jefe de Planta
('user2@test.com', 'pbkdf2:sha256:260000$fiRyeVmApEki8uvm$40d93cdea3f941010f3eedfafd228db15c41810ce625a691ff8cb2491300b010', 'Nicolas Torres Carvajal', 3); -- id_rol 3 = Veterinario

-- Lotes de ejemplo
INSERT IGNORE INTO lotes (numero_lote, propietario, granja, fecha_ingreso, hora_ingreso, cantidad_cerdos, peso_lote, placa_vehiculo, nombre_conductor, observaciones, id_usuario) VALUES
(2024010001, 'Carlos Alfonzo Lizcano', 'Granja El Paraiso', '2024-01-15', '08:30:00', 50, 1275.50, 'ABC123', 'Juan Pérez', 'Cerdos en buen estado', 2),
(2024020002, 'Ana Milena Martinez', 'Granja Buena Vista', '2024-02-20', '14:15:00', 30, 840.00, 'DEF456', 'María López', '(3)tres Cerdos caidos y (1)uno con muestras de fracturas', 2);

-- Auditoría de ejemplo
INSERT INTO auditoria (id_usuario, accion, nombre_tabla, id_registro, datos_antiguos, datos_nuevos) VALUES
(1, 'INSERT', 'usuarios', 1, NULL, '{"correo": "admin@oinc.com", "nombre": "Fabio Torres"}'),
(2, 'INSERT', 'lotes', 2024010001, NULL, '{"numero_lote": 2024010001, "propietario": "Carlos Alfonzo"}'),
(2, 'UPDATE', 'lotes', 2024020002, '{"peso": 800}', '{"peso": 840}');

-- USE oinc_db;
-- =============================================================================
-- ARCHIVO: 05_ampliacion_modelo_oinc.sql
-- DESCRIPCIÓN: Ampliación del modelo relacional, reglas ACID, triggers y 
--              procedimientos almacenados alineados con los Diagramas de 
--              Secuencia y Clases (RF-01 a RF-17) del Sistema OINC.
-- MOTOR: MySQL 8.0 (InnoDB / utf8mb4)
-- =============================================================================

USE oinc_db;

-- -----------------------------------------------------------------------------
-- 1. TABLAS DEL DOMINIO FALTANTES (Alineación con Diagrama de Clases UML)
-- -----------------------------------------------------------------------------

-- 1.1 Proveedores (RF-07)
CREATE TABLE IF NOT EXISTS proveedores (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    nombre VARCHAR(150) NOT NULL,
    nit VARCHAR(30) NOT NULL UNIQUE,
    telefono VARCHAR(30) NULL,
    estado_activo BOOLEAN NOT NULL DEFAULT TRUE,
    creado_en DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- 1.3 Cavas de Refrigeración (RF-12, RF-13, RF-14)
CREATE TABLE IF NOT EXISTS cavas_refrigeracion (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    nombre_cava VARCHAR(50) NOT NULL UNIQUE,
    capacidad_rieles INT NOT NULL CHECK (capacidad_rieles > 0),
    temperatura_actual DECIMAL(5,2) NOT NULL DEFAULT 2.00,
    estado_cava ENUM('ACTIVA', 'MANTENIMIENTO', 'FUERA_SERVICIO') NOT NULL DEFAULT 'ACTIVA'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- 1.4 Registro de Estancia y Maduración en Cava (RF-12, RF-13, RF-14)
CREATE TABLE IF NOT EXISTS registro_cava (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    canal_id BIGINT NOT NULL,
    cava_id BIGINT NOT NULL,
    numero_riel INT NOT NULL CHECK (numero_riel > 0),
    fecha_hora_ingreso DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    fecha_hora_salida DATETIME NULL,
    temperatura_inicial DECIMAL(5,2) NOT NULL,
    destino_despacho VARCHAR(150) NULL,
    horas_maduracion INT NULL,
    operario_id BIGINT NULL,
    INDEX idx_reg_cava_activo (canal_id, fecha_hora_salida),
    INDEX idx_reg_cava_inventario (cava_id, fecha_hora_salida),
    CONSTRAINT fk_reg_cava_canal FOREIGN KEY (canal_id) REFERENCES canales(id),
    CONSTRAINT fk_reg_cava_cava FOREIGN KEY (cava_id) REFERENCES cavas_refrigeracion(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- 1.5 Registros de Pesaje Automático por Punto de Control (RF-05 / RNF-03)
CREATE TABLE IF NOT EXISTS registro_pesaje (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    canal_id BIGINT NOT NULL,
    peso_obtenido DECIMAL(8,2) NOT NULL CHECK (peso_obtenido > 0),
    fecha_hora DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    punto_control ENUM('RECEPCION_PIE', 'CANAL_CALIENTE', 'CANAL_FRIA', 'DESPACHO') NOT NULL,
    trama_cruda VARCHAR(120) NULL,
    sincronizado_offline BOOLEAN NOT NULL DEFAULT FALSE,
    operario_id BIGINT NULL,
    INDEX idx_pesaje_canal_punto (canal_id, punto_control),
    INDEX idx_pesaje_fecha (fecha_hora),
    CONSTRAINT fk_pesaje_canal FOREIGN KEY (canal_id) REFERENCES canales(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- 1.6 Dictámenes Veterinarios Antemortem y Postmortem (RF-10)
CREATE TABLE IF NOT EXISTS dictamenes_veterinarios (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    canal_id BIGINT NOT NULL,
    tipo_inspeccion ENUM('ANTEMORTEM', 'POSTMORTEM') NOT NULL,
    dictamen ENUM('APROBADO', 'DECOMISO_PARCIAL', 'DECOMISO_TOTAL', 'RETENIDO') NOT NULL,
    causa_decomiso VARCHAR(255) NULL,
    peso_decomisado DECIMAL(8,2) NOT NULL DEFAULT 0.00 CHECK (peso_decomisado >= 0),
    fecha_hora DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    veterinario_id BIGINT NULL,
    INDEX idx_dictamen_canal (canal_id, tipo_inspeccion),
    CONSTRAINT fk_dictamen_canal FOREIGN KEY (canal_id) REFERENCES canales(id),
    CONSTRAINT chk_dictamen_decomiso CHECK (
        (dictamen IN ('DECOMISO_PARCIAL', 'DECOMISO_TOTAL') AND causa_decomiso IS NOT NULL AND peso_decomisado > 0)
        OR (dictamen NOT IN ('DECOMISO_PARCIAL', 'DECOMISO_TOTAL'))
    )
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- 1.7 Historial de Reportes de Trazabilidad Generados (RF-15)
CREATE TABLE IF NOT EXISTS reporte_trazabilidad (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    codigo_lote BIGINT NOT NULL,
    formato_exportacion ENUM('PDF', 'EXCEL') NOT NULL,
    fecha_generacion DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    usuario_id BIGINT NULL,
    INDEX idx_reporte_lote (codigo_lote, fecha_generacion)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- -----------------------------------------------------------------------------
-- 2. TRIGGER DE INTEGRIDAD SANITARIA (RF-10 - Diagrama 4.9)
-- -----------------------------------------------------------------------------
-- Si el médico veterinario registra un DECOMISO_TOTAL, la canal cambia 
-- automáticamente a estado 'DECOMISADA' impidiendo su ingreso a cava o despacho.

DROP TRIGGER IF EXISTS trg_dictamen_decomiso_total;
DELIMITER //
CREATE TRIGGER trg_dictamen_decomiso_total
AFTER INSERT ON dictamenes_veterinarios
FOR EACH ROW
BEGIN
    IF NEW.dictamen = 'DECOMISO_TOTAL' THEN
        UPDATE canales
        SET estado_canal = 'DECOMISADA'
        WHERE id = NEW.canal_id;
    END IF;
END //
DELIMITER ;

-- -----------------------------------------------------------------------------
-- 3. PROCEDIMIENTOS ALMACENADOS TRANSACCIONALES (ACID)
-- -----------------------------------------------------------------------------

-- 3.1 Traslado Atómico de Animales entre Corrales (RF-09 - Diagrama 4.7)
DROP PROCEDURE IF EXISTS sp_trasladar_animales_corral;
DELIMITER //
CREATE PROCEDURE sp_trasladar_animales_corral(
    IN p_corral_origen_id BIGINT,
    IN p_corral_destino_id BIGINT,
    IN p_cantidad INT
)
BEGIN
    DECLARE v_cant_origen INT DEFAULT 0;
    DECLARE v_cant_destino INT DEFAULT 0;
    DECLARE v_cap_destino INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    IF p_cantidad <= 0 OR p_corral_origen_id = p_corral_destino_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cantidad inválida o corrales idénticos.';
    END IF;

    START TRANSACTION;

    -- Bloqueo determinístico en orden de ID para evitar Deadlocks
    IF p_corral_origen_id < p_corral_destino_id THEN
        SELECT ocupacion_actual INTO v_cant_origen FROM corrales WHERE id = p_corral_origen_id FOR UPDATE;
        SELECT ocupacion_actual, capacidad_maxima INTO v_cant_destino, v_cap_destino FROM corrales WHERE id = p_corral_destino_id FOR UPDATE;
    ELSE
        SELECT ocupacion_actual, capacidad_maxima INTO v_cant_destino, v_cap_destino FROM corrales WHERE id = p_corral_destino_id FOR UPDATE;
        SELECT ocupacion_actual INTO v_cant_origen FROM corrales WHERE id = p_corral_origen_id FOR UPDATE;
    END IF;

    IF v_cant_origen < p_cantidad THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Corral origen sin animales suficientes.';
    END IF;

    IF (v_cant_destino + p_cantidad) > v_cap_destino THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Capacidad máxima excedida en corral destino.';
    END IF;

    UPDATE corrales SET ocupacion_actual = ocupacion_actual - p_cantidad WHERE id = p_corral_origen_id;
    UPDATE corrales SET ocupacion_actual = ocupacion_actual + p_cantidad WHERE id = p_corral_destino_id;

    COMMIT;
END //
DELIMITER ;

-- 3.2 Registrar Entrada a Cava con Validación de Riel y Estado (RF-12 - Diagrama 4.10)
DROP PROCEDURE IF EXISTS sp_registrar_entrada_cava;
DELIMITER //
CREATE PROCEDURE sp_registrar_entrada_cava(
    IN p_canal_id BIGINT,
    IN p_cava_id BIGINT,
    IN p_numero_riel INT,
    IN p_temperatura_inicial DECIMAL(5,2),
    IN p_operario_id BIGINT
)
BEGIN
    DECLARE v_estado_canal VARCHAR(30);
    DECLARE v_cap_rieles INT;
    DECLARE v_nombre_cava VARCHAR(50);
    DECLARE v_activa INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    SELECT estado_canal INTO v_estado_canal FROM canales WHERE id = p_canal_id FOR UPDATE;
    IF v_estado_canal IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Canal no encontrada.';
    END IF;
    IF v_estado_canal = 'DECOMISADA' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Operación rechazada: la canal está DECOMISADA.';
    END IF;

    SELECT capacidad_rieles, nombre_cava INTO v_cap_rieles, v_nombre_cava 
    FROM cavas_refrigeracion WHERE id = p_cava_id;
    IF v_cap_rieles IS NULL OR p_numero_riel > v_cap_rieles THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cava inexistente o número de riel fuera de capacidad.';
    END IF;

    SELECT COUNT(*) INTO v_activa FROM registro_cava 
    WHERE canal_id = p_canal_id AND fecha_hora_salida IS NULL;
    IF v_activa > 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Conflicto: la canal ya tiene una estancia activa en cava.';
    END IF;

    INSERT INTO registro_cava (canal_id, cava_id, numero_riel, temperatura_inicial, operario_id)
    VALUES (p_canal_id, p_cava_id, p_numero_riel, p_temperatura_inicial, p_operario_id);

    UPDATE canales 
    SET estado_canal = 'EN_CAVA', cava_asignada = v_nombre_cava 
    WHERE id = p_canal_id;

    COMMIT;
END //
DELIMITER ;

-- 3.3 Registrar Salida de Cava y Calcular Horas de Maduración (RF-13 - Diagrama 4.11)
DROP PROCEDURE IF EXISTS sp_registrar_salida_cava;
DELIMITER //
CREATE PROCEDURE sp_registrar_salida_cava(
    IN p_canal_id BIGINT,
    IN p_destino_despacho VARCHAR(150)
)
BEGIN
    DECLARE v_reg_id BIGINT;
    DECLARE v_ingreso DATETIME;
    DECLARE v_horas INT;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    SELECT id, fecha_hora_ingreso INTO v_reg_id, v_ingreso
    FROM registro_cava
    WHERE canal_id = p_canal_id AND fecha_hora_salida IS NULL
    FOR UPDATE;

    IF v_reg_id IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Conflicto: la canal no se encuentra actualmente en cava.';
    END IF;

    SET v_horas = TIMESTAMPDIFF(HOUR, v_ingreso, NOW());

    UPDATE registro_cava
    SET fecha_hora_salida = NOW(),
        destino_despacho = p_destino_despacho,
        horas_maduracion = v_horas
    WHERE id = v_reg_id;

    UPDATE canales
    SET estado_canal = 'REMISIONADA'
    WHERE id = p_canal_id;

    COMMIT;
    SELECT v_reg_id AS registro_cava_id, v_horas AS horas_maduracion_calculadas;
END //
DELIMITER ;

-- -----------------------------------------------------------------------------
-- 4. DATOS INICIALES DE CATÁLOGO (Proveedores, Corrales y Cavas)
-- -----------------------------------------------------------------------------
INSERT IGNORE INTO proveedores (id, nombre, nit, telefono) VALUES
(1, 'Porcícola San Martín S.A.S.', '900123456-1', '3104567890'),
(2, 'Granja El Porvenir del Caquetá', '800987654-3', '3129876543');

INSERT IGNORE INTO corrales (id, codigo_corral, tipo_corral, capacidad_maxima, ocupacion_actual, estado) VALUES
(1, 'CORRAL-01', 'BENEFICIO', 120, 80, 'DISPONIBLE'),
(2, 'CORRAL-02', 'BENEFICIO', 120, 20, 'DISPONIBLE'),
(3, 'CORRAL-OBS-01', 'OBSERVACION', 30, 0, 'DISPONIBLE');

INSERT IGNORE INTO cavas_refrigeracion (id, nombre_cava, capacidad_rieles, temperatura_actual, estado_cava) VALUES
(1, 'CAVA-01', 50, 1.80, 'ACTIVA'),
(2, 'CAVA-02', 50, 2.10, 'ACTIVA'),
(3, 'CAVA-03', 40, 1.50, 'ACTIVA');
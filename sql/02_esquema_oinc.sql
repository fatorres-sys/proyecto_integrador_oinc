USE oinc_db;

CREATE INDEX idx_lotes_fecha_cantidad
    ON lotes (fecha_ingreso, cantidad_cerdos);

CREATE TABLE IF NOT EXISTS corrales (
    id INT AUTO_INCREMENT PRIMARY KEY,
    codigo_corral VARCHAR(20) NOT NULL UNIQUE,
    tipo_corral ENUM('BENEFICIO', 'OBSERVACION') NOT NULL DEFAULT 'BENEFICIO',
    capacidad_maxima INT NOT NULL CHECK (capacidad_maxima > 0),
    ocupacion_actual INT NOT NULL DEFAULT 0 CHECK (ocupacion_actual >= 0),
    estado ENUM('DISPONIBLE', 'LLENO', 'MANTENIMIENTO') NOT NULL DEFAULT 'DISPONIBLE',
    actualizado_en TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX idx_corrales_tipo_estado (tipo_corral, estado)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS programacion_beneficio (
    id INT AUTO_INCREMENT PRIMARY KEY,
    lote_id BIGINT NOT NULL,
    corral_id INT NOT NULL,
    usuario_programador_id INT NULL,
    fecha_hora_programada DATETIME NOT NULL,
    peso_pie_total_kg DECIMAL(10,2) NOT NULL CHECK (peso_pie_total_kg > 0),
    cantidad_animales INT NOT NULL CHECK (cantidad_animales > 0),
    estado_programacion ENUM('PROGRAMADO', 'EN_PROCESO', 'COMPLETADO', 'CANCELADO') NOT NULL DEFAULT 'PROGRAMADO',
    observaciones VARCHAR(255) NULL,
    creado_en TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_prog_fecha_estado (fecha_hora_programada, estado_programacion),
    INDEX idx_prog_lote (lote_id),
    CONSTRAINT fk_prog_lote FOREIGN KEY (lote_id) REFERENCES lotes(numero_lote),
    CONSTRAINT fk_prog_corral FOREIGN KEY (corral_id) REFERENCES corrales(id),
    CONSTRAINT fk_prog_usuario FOREIGN KEY (usuario_programador_id) REFERENCES usuarios(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS inspeccion_antemortem (
    id INT AUTO_INCREMENT PRIMARY KEY,
    lote_id BIGINT NOT NULL,
    inspector_id INT NULL,
    animales_inspeccionados INT NOT NULL CHECK (animales_inspeccionados >= 0),
    animales_aptos INT NOT NULL CHECK (animales_aptos >= 0),
    animales_observacion INT NOT NULL DEFAULT 0 CHECK (animales_observacion >= 0),
    animales_decomisados INT NOT NULL DEFAULT 0 CHECK (animales_decomisados >= 0),
    dictamen ENUM('APROBADO', 'OBSERVACION', 'DECOMISO_PARCIAL', 'DECOMISO_TOTAL') NOT NULL,
    hallazgos VARCHAR(300) NULL,
    inspeccionado_en DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_antemortem_lote_dictamen (lote_id, dictamen),
    CONSTRAINT fk_antemortem_lote FOREIGN KEY (lote_id) REFERENCES lotes(numero_lote),
    CONSTRAINT fk_antemortem_inspector FOREIGN KEY (inspector_id) REFERENCES usuarios(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS canales (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    lote_id BIGINT NOT NULL,
    numero_manilla VARCHAR(30) NOT NULL UNIQUE,
    cava_asignada VARCHAR(30) NOT NULL,
    peso_caliente_kg DECIMAL(8,2) NOT NULL CHECK (peso_caliente_kg > 0),
    grasa_dorsal_mm DECIMAL(5,2) NOT NULL CHECK (grasa_dorsal_mm >= 0),
    porcentaje_magro DECIMAL(5,2) NOT NULL CHECK (porcentaje_magro BETWEEN 0 AND 100),
    peso_fria_kg DECIMAL(8,2) NULL CHECK (peso_fria_kg IS NULL OR peso_fria_kg > 0),
    estado_canal ENUM('EN_BENEFICIO', 'EN_CAVA', 'REMISIONADA', 'DECOMISADA') NOT NULL DEFAULT 'EN_CAVA',
    fecha_beneficio DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    fecha_pesaje_fria DATETIME NULL,
    INDEX idx_canales_lote_estado (lote_id, estado_canal),
    INDEX idx_canales_cava_estado (cava_asignada, estado_canal),
    INDEX idx_canales_fecha_beneficio (fecha_beneficio),
    CONSTRAINT fk_canales_lote FOREIGN KEY (lote_id) REFERENCES lotes(numero_lote)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS remisiones (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    canal_id BIGINT NOT NULL,
    lote_id BIGINT NOT NULL,
    guia_movilizacion VARCHAR(40) NOT NULL UNIQUE,
    carta_calidad_codigo VARCHAR(40) NOT NULL UNIQUE,
    destino_cliente VARCHAR(120) NOT NULL,
    peso_despacho_kg DECIMAL(8,2) NOT NULL CHECK (peso_despacho_kg > 0),
    estado_remision ENUM('EMITIDA', 'EN_TRANSITO', 'ENTREGADA', 'ANULADA') NOT NULL DEFAULT 'EMITIDA',
    fecha_remision DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_remisiones_fecha_estado (fecha_remision, estado_remision),
    INDEX idx_remisiones_lote (lote_id),
    CONSTRAINT fk_remisiones_canal FOREIGN KEY (canal_id) REFERENCES canales(id),
    CONSTRAINT fk_remisiones_lote FOREIGN KEY (lote_id) REFERENCES lotes(numero_lote)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
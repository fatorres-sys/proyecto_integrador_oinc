-- =============================================================================
-- ARCHIVO: 06_ajustes_sustentacion.sql
-- Se ejecuta DESPUÉS de init.sql, 02, 03 y 05. Se puede correr más de una vez.
--   1. Relaciones (FK) que faltaban en el modelo
--   2. Regla de coherencia en la inspección antemortem
--   3. Procedimientos corregidos: entrada a cava, remisión y datos de prueba
-- =============================================================================
USE oinc_db;

-- -----------------------------------------------------------------------------
-- 1. RELACIONES FALTANTES
-- -----------------------------------------------------------------------------
-- usuarios.id es INT y estas columnas eran BIGINT. MySQL exige el mismo tipo
-- en ambos lados para crear la llave foránea.
ALTER TABLE registro_cava           MODIFY operario_id    INT NULL;
ALTER TABLE registro_pesaje         MODIFY operario_id    INT NULL;
ALTER TABLE dictamenes_veterinarios MODIFY veterinario_id INT NULL;
ALTER TABLE reporte_trazabilidad    MODIFY usuario_id     INT NULL;

-- Auxiliar: ejecuta el ALTER solo si la restricción todavía no existe
DROP PROCEDURE IF EXISTS sp_aux_agregar_restriccion;
DELIMITER //
CREATE PROCEDURE sp_aux_agregar_restriccion(
    IN p_tabla VARCHAR(64), IN p_nombre VARCHAR(64), IN p_definicion VARCHAR(500)
)
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.table_constraints
        WHERE constraint_schema = DATABASE()
          AND table_name = p_tabla AND constraint_name = p_nombre
    ) THEN
        SET @ddl = CONCAT('ALTER TABLE ', p_tabla, ' ADD CONSTRAINT ', p_nombre, ' ', p_definicion);
        PREPARE stmt FROM @ddl;
        EXECUTE stmt;
        DEALLOCATE PREPARE stmt;
    END IF;
END //

-- Auxiliar: agrega lotes.id_proveedor solo si no existe
DROP PROCEDURE IF EXISTS sp_aux_columna_proveedor //
CREATE PROCEDURE sp_aux_columna_proveedor()
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = DATABASE() AND table_name = 'lotes' AND column_name = 'id_proveedor'
    ) THEN
        ALTER TABLE lotes ADD COLUMN id_proveedor BIGINT NULL;
    END IF;
END //
DELIMITER ;

-- La columna queda al final y acepta NULL, así la aplicación Flask sigue igual
CALL sp_aux_columna_proveedor();

CALL sp_aux_agregar_restriccion('lotes', 'fk_lotes_proveedor',
    'FOREIGN KEY (id_proveedor) REFERENCES proveedores(id)');
CALL sp_aux_agregar_restriccion('registro_cava', 'fk_reg_cava_operario',
    'FOREIGN KEY (operario_id) REFERENCES usuarios(id)');
CALL sp_aux_agregar_restriccion('registro_pesaje', 'fk_pesaje_operario',
    'FOREIGN KEY (operario_id) REFERENCES usuarios(id)');
CALL sp_aux_agregar_restriccion('dictamenes_veterinarios', 'fk_dictamen_veterinario',
    'FOREIGN KEY (veterinario_id) REFERENCES usuarios(id)');
CALL sp_aux_agregar_restriccion('reporte_trazabilidad', 'fk_reporte_lote',
    'FOREIGN KEY (codigo_lote) REFERENCES lotes(numero_lote)');
CALL sp_aux_agregar_restriccion('reporte_trazabilidad', 'fk_reporte_usuario',
    'FOREIGN KEY (usuario_id) REFERENCES usuarios(id)');

-- -----------------------------------------------------------------------------
-- 2. COHERENCIA EN LA INSPECCIÓN
-- -----------------------------------------------------------------------------
-- Antes se podían inspeccionar 10 animales y reportar 50 aptos
CALL sp_aux_agregar_restriccion('inspeccion_antemortem', 'chk_antemortem_suma',
    'CHECK (animales_aptos + animales_observacion + animales_decomisados = animales_inspeccionados)');

DROP PROCEDURE sp_aux_agregar_restriccion;
DROP PROCEDURE sp_aux_columna_proveedor;

-- -----------------------------------------------------------------------------
-- 3. PROCEDIMIENTOS CORREGIDOS
-- -----------------------------------------------------------------------------
DELIMITER //

-- 3.1 Entrada a cava: ahora rechaza riel ocupado, cava inactiva y canal ya remisionada
DROP PROCEDURE IF EXISTS sp_registrar_entrada_cava //
CREATE PROCEDURE sp_registrar_entrada_cava(
    IN p_canal_id BIGINT,
    IN p_cava_id BIGINT,
    IN p_numero_riel INT,
    IN p_temperatura_inicial DECIMAL(5,2),
    IN p_operario_id INT
)
BEGIN
    DECLARE v_estado_canal VARCHAR(30);
    DECLARE v_cap_rieles INT;
    DECLARE v_nombre_cava VARCHAR(50);
    DECLARE v_estado_cava VARCHAR(20);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    SELECT estado_canal INTO v_estado_canal
    FROM canales WHERE id = p_canal_id FOR UPDATE;

    IF v_estado_canal IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Canal no encontrada.';
    END IF;
    IF v_estado_canal IN ('DECOMISADA', 'REMISIONADA') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Operación rechazada: la canal está DECOMISADA o REMISIONADA.';
    END IF;

    -- Se bloquea la cava: dos operarios no pueden tomar el mismo riel a la vez
    SELECT capacidad_rieles, nombre_cava, estado_cava
      INTO v_cap_rieles, v_nombre_cava, v_estado_cava
    FROM cavas_refrigeracion WHERE id = p_cava_id FOR UPDATE;

    IF v_cap_rieles IS NULL OR p_numero_riel > v_cap_rieles THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cava inexistente o número de riel fuera de capacidad.';
    END IF;
    IF v_estado_cava <> 'ACTIVA' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La cava no está ACTIVA.';
    END IF;

    IF EXISTS (SELECT 1 FROM registro_cava
               WHERE canal_id = p_canal_id AND fecha_hora_salida IS NULL) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Conflicto: la canal ya tiene una estancia activa en cava.';
    END IF;
    IF EXISTS (SELECT 1 FROM registro_cava
               WHERE cava_id = p_cava_id AND numero_riel = p_numero_riel
                 AND fecha_hora_salida IS NULL) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Conflicto: el riel ya está ocupado por otra canal.';
    END IF;

    INSERT INTO registro_cava (canal_id, cava_id, numero_riel, temperatura_inicial, operario_id)
    VALUES (p_canal_id, p_cava_id, p_numero_riel, p_temperatura_inicial, p_operario_id);

    UPDATE canales
    SET estado_canal = 'EN_CAVA', cava_asignada = v_nombre_cava
    WHERE id = p_canal_id;

    COMMIT;
END //

-- 3.2 Remisión: ahora funciona después de sp_registrar_salida_cava, comprueba que
--     el lote sea el de la canal y no deja remisionar dos veces
DROP PROCEDURE IF EXISTS sp_registrar_remision_segura //
CREATE PROCEDURE sp_registrar_remision_segura(
    IN p_canal_id BIGINT,
    IN p_lote_id BIGINT,
    IN p_guia VARCHAR(40),
    IN p_carta_calidad VARCHAR(40),
    IN p_destino VARCHAR(120),
    IN p_peso_despacho DECIMAL(8,2)
)
BEGIN
    DECLARE v_estado_actual VARCHAR(20);
    DECLARE v_lote_canal BIGINT;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    SET TRANSACTION ISOLATION LEVEL SERIALIZABLE;
    START TRANSACTION;

    SELECT estado_canal, lote_id INTO v_estado_actual, v_lote_canal
    FROM canales WHERE id = p_canal_id FOR UPDATE;

    IF v_estado_actual IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La canal indicada no existe';
    END IF;
    IF v_estado_actual NOT IN ('EN_CAVA', 'REMISIONADA') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La canal no está disponible para despacho';
    END IF;
    IF v_lote_canal <> p_lote_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El lote no corresponde a la canal';
    END IF;
    IF EXISTS (SELECT 1 FROM remisiones
               WHERE canal_id = p_canal_id AND estado_remision <> 'ANULADA') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La canal ya tiene una remisión vigente';
    END IF;

    INSERT INTO remisiones (canal_id, lote_id, guia_movilizacion, carta_calidad_codigo,
                            destino_cliente, peso_despacho_kg, estado_remision)
    VALUES (p_canal_id, p_lote_id, p_guia, p_carta_calidad, p_destino, p_peso_despacho, 'EMITIDA');

    -- Si nadie registró la salida de cava, se cierra aquí y el riel queda libre
    UPDATE registro_cava
    SET fecha_hora_salida = NOW(),
        destino_despacho = p_destino,
        horas_maduracion = TIMESTAMPDIFF(HOUR, fecha_hora_ingreso, NOW())
    WHERE canal_id = p_canal_id AND fecha_hora_salida IS NULL;

    UPDATE canales
    SET estado_canal = 'REMISIONADA',
        peso_fria_kg = COALESCE(peso_fria_kg, p_peso_despacho),
        fecha_pesaje_fria = COALESCE(fecha_pesaje_fria, NOW())
    WHERE id = p_canal_id;

    COMMIT;
END //

-- 3.3 Datos de prueba: ahora se puede ejecutar varias veces sin manillas repetidas
DROP PROCEDURE IF EXISTS sp_poblar_canales_prueba //
CREATE PROCEDURE sp_poblar_canales_prueba(IN p_cantidad INT)
BEGIN
    DECLARE v_i INT DEFAULT 1;
    DECLARE v_base BIGINT DEFAULT 0;
    DECLARE v_lote_id BIGINT;
    DECLARE v_peso DECIMAL(8,2);
    DECLARE v_grasa DECIMAL(5,2);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    SELECT MIN(numero_lote) INTO v_lote_id FROM lotes;
    IF v_lote_id IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Debe existir al menos un lote antes de poblar canales';
    END IF;

    SELECT COALESCE(MAX(CAST(SUBSTRING(numero_manilla, 5) AS UNSIGNED)), 0) INTO v_base
    FROM canales WHERE numero_manilla REGEXP '^MNL-[0-9]+$';

    START TRANSACTION;
    WHILE v_i <= p_cantidad DO
        SET v_peso  = ROUND(72 + (RAND() * 36), 2);
        SET v_grasa = ROUND(8 + (RAND() * 14), 2);

        INSERT INTO canales (lote_id, numero_manilla, cava_asignada, peso_caliente_kg,
                             grasa_dorsal_mm, porcentaje_magro, peso_fria_kg, estado_canal,
                             fecha_beneficio, fecha_pesaje_fria)
        VALUES (v_lote_id,
                CONCAT('MNL-', LPAD(v_base + v_i, 7, '0')),
                IF(v_i % 3 = 0, 'CAVA-02', 'CAVA-01'),
                v_peso,
                v_grasa,
                ROUND(52 + (RAND() * 12) - (v_grasa * 0.25), 2),
                ROUND(v_peso * (0.975 + (RAND() * 0.015)), 2),
                IF(v_i % 5 = 0, 'REMISIONADA', 'EN_CAVA'),
                DATE_SUB(NOW(), INTERVAL (v_i % 30) DAY),
                DATE_SUB(NOW(), INTERVAL (v_i % 30) DAY));
        SET v_i = v_i + 1;
    END WHILE;
    COMMIT;
END //
DELIMITER ;

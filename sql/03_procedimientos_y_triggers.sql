USE oinc_db;

DELIMITER $$

DROP PROCEDURE IF EXISTS sp_poblar_canales_prueba$$
CREATE PROCEDURE sp_poblar_canales_prueba(IN p_cantidad INT)
BEGIN
    DECLARE v_i INT DEFAULT 1;
    DECLARE v_lote_id BIGINT;
    DECLARE v_peso_caliente DECIMAL(8,2);
    DECLARE v_grasa DECIMAL(5,2);
    DECLARE v_magro DECIMAL(5,2);
    DECLARE v_peso_fria DECIMAL(8,2);

    SELECT numero_lote INTO v_lote_id FROM lotes ORDER BY numero_lote ASC LIMIT 1;
    IF v_lote_id IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Debe existir al menos un registro en la tabla lotes antes de poblar canales';
    END IF;

    START TRANSACTION;
    WHILE v_i <= p_cantidad DO
        SET v_peso_caliente = ROUND(72 + (RAND() * 36), 2);
        SET v_grasa = ROUND(8 + (RAND() * 14), 2);
        SET v_magro = ROUND(52 + (RAND() * 12) - (v_grasa * 0.25), 2);
        SET v_peso_fria = ROUND(v_peso_caliente * (0.975 + (RAND() * 0.015)), 2);

        INSERT INTO canales (
            lote_id,
            numero_manilla,
            cava_asignada,
            peso_caliente_kg,
            grasa_dorsal_mm,
            porcentaje_magro,
            peso_fria_kg,
            estado_canal,
            fecha_beneficio,
            fecha_pesaje_fria
        )
        VALUES (
            v_lote_id,
            CONCAT('MNL-', LPAD(v_i, 7, '0')),
            CASE WHEN v_i % 3 = 0 THEN 'CAVA-02' ELSE 'CAVA-01' END,
            v_peso_caliente,
            v_grasa,
            v_magro,
            v_peso_fria,
            CASE WHEN v_i % 5 = 0 THEN 'REMISIONADA' ELSE 'EN_CAVA' END,
            DATE_SUB(NOW(), INTERVAL (v_i % 30) DAY),
            DATE_SUB(NOW(), INTERVAL (v_i % 30) DAY)
        );

        SET v_i = v_i + 1;
    END WHILE;
    COMMIT;
END$$

DROP PROCEDURE IF EXISTS sp_registrar_remision_segura$$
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
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    SET TRANSACTION ISOLATION LEVEL SERIALIZABLE;
    START TRANSACTION;

    SELECT estado_canal
      INTO v_estado_actual
      FROM canales
     WHERE id = p_canal_id
     FOR UPDATE;

    IF v_estado_actual IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La canal indicada no existe';
    ELSEIF v_estado_actual <> 'EN_CAVA' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Solo se pueden remisionar canales en estado EN_CAVA';
    END IF;

    INSERT INTO remisiones (
        canal_id,
        lote_id,
        guia_movilizacion,
        carta_calidad_codigo,
        destino_cliente,
        peso_despacho_kg,
        estado_remision
    )
    VALUES (
        p_canal_id,
        p_lote_id,
        p_guia,
        p_carta_calidad,
        p_destino,
        p_peso_despacho,
        'EMITIDA'
    );

    UPDATE canales
       SET estado_canal = 'REMISIONADA',
           peso_fria_kg = COALESCE(peso_fria_kg, p_peso_despacho),
           fecha_pesaje_fria = COALESCE(fecha_pesaje_fria, NOW())
     WHERE id = p_canal_id;

    COMMIT;
END$$

DROP TRIGGER IF EXISTS trg_canales_after_update_auditoria$$
CREATE TRIGGER trg_canales_after_update_auditoria
AFTER UPDATE ON canales
FOR EACH ROW
BEGIN
    IF OLD.estado_canal <> NEW.estado_canal OR IFNULL(OLD.peso_fria_kg, -1) <> IFNULL(NEW.peso_fria_kg, -1) THEN
        INSERT INTO auditoria (
            nombre_tabla,
            accion,
            id_registro,
            datos_antiguos,
            datos_nuevos
        )
        VALUES (
            'canales',
            'UPDATE',
            NEW.id,
            JSON_OBJECT(
                'numero_manilla', OLD.numero_manilla,
                'estado_canal', OLD.estado_canal,
                'peso_fria_kg', OLD.peso_fria_kg
            ),
            JSON_OBJECT(
                'numero_manilla', NEW.numero_manilla,
                'estado_canal', NEW.estado_canal,
                'peso_fria_kg', NEW.peso_fria_kg
            )
        );
    END IF;
END$$

DELIMITER ;
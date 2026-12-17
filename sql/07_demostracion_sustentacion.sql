-- =============================================================================
-- ARCHIVO: 07_demostracion_sustentacion.sql
-- Bloques para ir ejecutando uno por uno frente al profesor.
-- Antes de la clase: CALL sp_poblar_canales_prueba(5000);
-- =============================================================================
USE oinc_db;

-- -----------------------------------------------------------------------------
-- BLOQUE 1. RELACIONES: el lado N es la tabla que tiene la llave foránea
-- -----------------------------------------------------------------------------
SELECT referenced_table_name AS lado_uno,
       table_name            AS lado_muchos,
       column_name           AS llave_foranea
FROM information_schema.key_column_usage
WHERE table_schema = 'oinc_db' AND referenced_table_name IS NOT NULL
ORDER BY lado_uno, lado_muchos;

-- -----------------------------------------------------------------------------
-- BLOQUE 2. ÍNDICES
-- -----------------------------------------------------------------------------
SHOW INDEX FROM canales;

-- Todos los índices de la base, con su tipo
SELECT table_name AS tabla, index_name AS indice, index_type AS tipo,
       GROUP_CONCAT(column_name ORDER BY seq_in_index) AS columnas
FROM information_schema.statistics
WHERE table_schema = 'oinc_db'
GROUP BY table_name, index_name, index_type
ORDER BY table_name, index_name;

-- Misma consulta sin índice y con índice: comparar las columnas type, key y rows
EXPLAIN SELECT id, peso_fria_kg
FROM canales IGNORE INDEX (idx_canales_fecha_beneficio)
WHERE fecha_beneficio >= DATE_SUB(NOW(), INTERVAL 1 DAY);

EXPLAIN SELECT id, peso_fria_kg
FROM canales
WHERE fecha_beneficio >= DATE_SUB(NOW(), INTERVAL 1 DAY);

-- -----------------------------------------------------------------------------
-- BLOQUE 3. PROCEDIMIENTOS
-- -----------------------------------------------------------------------------
-- Se crean dos canales nuevas para no depender de los datos anteriores
CALL sp_poblar_canales_prueba(2);
SELECT MAX(id) INTO @canal_b FROM canales;
SELECT MAX(id) INTO @canal_a FROM canales WHERE id < @canal_b;
SELECT lote_id INTO @lote FROM canales WHERE id = @canal_a;
SELECT MIN(r.n) INTO @riel
FROM (WITH RECURSIVE s(n) AS (SELECT 1 UNION ALL SELECT n + 1 FROM s WHERE n < 50) SELECT n FROM s) r
WHERE r.n NOT IN (SELECT numero_riel FROM registro_cava WHERE cava_id = 1 AND fecha_hora_salida IS NULL);

CALL sp_registrar_entrada_cava(@canal_a, 1, @riel, 2.00, 1);
CALL sp_registrar_salida_cava(@canal_a, 'Frigorífico del Sur');
CALL sp_registrar_remision_segura(@canal_a, @lote, CONCAT('GUIA-', @canal_a),
                                  CONCAT('CC-', @canal_a), 'Frigorífico del Sur', 85.00);

SELECT id, canal_id, guia_movilizacion, estado_remision
FROM remisiones WHERE canal_id = @canal_a;

-- -----------------------------------------------------------------------------
-- BLOQUE 4. TRIGGERS: un solo INSERT dispara dos triggers en cadena
-- -----------------------------------------------------------------------------
SELECT id, estado_canal FROM canales WHERE id = @canal_b;

INSERT INTO dictamenes_veterinarios
    (canal_id, tipo_inspeccion, dictamen, causa_decomiso, peso_decomisado, veterinario_id)
VALUES (@canal_b, 'POSTMORTEM', 'DECOMISO_TOTAL', 'Absceso generalizado', 80.00, 3);

-- 1) trg_dictamen_decomiso_total cambió el estado de la canal
SELECT id, estado_canal FROM canales WHERE id = @canal_b;
-- 2) trg_canales_after_update_auditoria guardó el antes y el después
SELECT accion, id_registro, datos_antiguos, datos_nuevos
FROM auditoria WHERE nombre_tabla = 'canales' ORDER BY id DESC LIMIT 1;

-- -----------------------------------------------------------------------------
-- BLOQUE 5. REGLAS QUE DEBEN FALLAR (ejecutar una a la vez, el error es lo esperado)
-- -----------------------------------------------------------------------------
-- Remisionar dos veces la misma canal:
--   CALL sp_registrar_remision_segura(@canal_a, @lote, 'GUIA-X', 'CC-X', 'Otro cliente', 85.00);
-- Trasladar más animales de los que hay en el corral:
--   CALL sp_trasladar_animales_corral(1, 2, 500);
-- Meter a cava una canal decomisada:
--   CALL sp_registrar_entrada_cava(@canal_b, 1, 10, 2.00, 1);

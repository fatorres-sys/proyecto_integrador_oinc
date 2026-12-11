USE oinc_db;

SELECT
    c.id,
    c.numero_manilla,
    c.cava_asignada,
    c.peso_caliente_kg,
    c.peso_fria_kg,
    ROUND(c.peso_caliente_kg - COALESCE(c.peso_fria_kg, c.peso_caliente_kg), 2) AS merma_kg,
    c.porcentaje_magro,
    c.estado_canal
FROM canales AS c
INNER JOIN lotes AS l ON l.numero_lote = c.lote_id
WHERE c.estado_canal = 'EN_CAVA'
  AND c.fecha_beneficio >= DATE_SUB(NOW(), INTERVAL 7 DAY)
ORDER BY c.id DESC
LIMIT 50;

WITH metricas_cava AS (
    SELECT
        cava_asignada,
        numero_manilla,
        peso_caliente_kg,
        peso_fria_kg,
        porcentaje_magro,
        ROW_NUMBER() OVER (PARTITION BY cava_asignada ORDER BY porcentaje_magro DESC) AS puesto_magro,
        DENSE_RANK() OVER (PARTITION BY cava_asignada ORDER BY peso_fria_kg DESC) AS rank_peso_fria,
        SUM(COALESCE(peso_fria_kg, peso_caliente_kg)) OVER (
            PARTITION BY cava_asignada
            ORDER BY id
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS peso_acumulado_cava_kg,
        LAG(peso_fria_kg) OVER (PARTITION BY cava_asignada ORDER BY id) AS peso_fria_anterior_kg
    FROM canales
)
SELECT
    cava_asignada,
    numero_manilla,
    porcentaje_magro,
    puesto_magro,
    rank_peso_fria,
    peso_fria_kg,
    peso_fria_anterior_kg,
    peso_acumulado_cava_kg
FROM metricas_cava
WHERE puesto_magro <= 10
LIMIT 50;

WITH RECURSIVE escalones_control (nivel, rol_revision, tiempo_sla_minutos) AS (
    SELECT 1, CAST('Operario de Báscula / Corral' AS CHAR(100)), 5
    UNION ALL
    SELECT nivel + 1,
           CASE nivel + 1
               WHEN 2 THEN 'Inspector Antemortem / Calidad'
               WHEN 3 THEN 'Analista de Consolidación de Planta'
               WHEN 4 THEN 'Jefe / Director de Planta OINC'
           END,
           tiempo_sla_minutos * 2
    FROM escalones_control
    WHERE nivel < 4
)
SELECT nivel, rol_revision, tiempo_sla_minutos
FROM escalones_control;

SHOW INDEX FROM canales;
ANALYZE TABLE canales;
EXPLAIN
SELECT id, numero_manilla, peso_fria_kg
FROM canales
WHERE cava_asignada = 'CAVA-01' AND estado_canal = 'EN_CAVA';
SHOW FULL PROCESSLIST;
SHOW GLOBAL STATUS LIKE 'Threads_connected';
SHOW ENGINE INNODB STATUS;
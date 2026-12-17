-- =============================================================================
-- ARCHIVO: 08_aislamiento_dos_sesiones.sql
-- NO se ejecuta completo. Se abren DOS terminales y se copian los pasos en orden.
-- No usar phpMyAdmin aquí: cada consulta abre y cierra su propia conexión, así
-- que la transacción no queda abierta.
--
-- En cada terminal:
--   docker exec -it oinc_mysql_db mysql -uroot -p --default-character-set=utf8mb4 oinc_db
-- =============================================================================

-- ----- PRUEBA 1: READ UNCOMMITTED deja ver datos sin confirmar (lectura sucia)
-- [A]
SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;
START TRANSACTION;
SELECT ocupacion_actual FROM corrales WHERE id = 1;      -- valor original
-- [B]
START TRANSACTION;
UPDATE corrales SET ocupacion_actual = 5 WHERE id = 1;   -- sin COMMIT
-- [A]
SELECT ocupacion_actual FROM corrales WHERE id = 1;      -- muestra 5: lectura sucia
-- [B]
ROLLBACK;                                                -- ese 5 nunca existió
-- [A]
COMMIT;

-- ----- PRUEBA 2: REPEATABLE READ (el que trae MySQL) mantiene la misma foto
-- [A]
SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;
SELECT @@transaction_isolation;
START TRANSACTION;
SELECT ocupacion_actual FROM corrales WHERE id = 1;      -- valor original
-- [B]
CALL sp_trasladar_animales_corral(1, 2, 5);              -- este sí hace COMMIT
-- [A]
SELECT ocupacion_actual FROM corrales WHERE id = 1;      -- sigue el valor original
COMMIT;
SELECT ocupacion_actual FROM corrales WHERE id = 1;      -- ahora sí, 5 menos

-- ----- PRUEBA 3: bloqueo con FOR UPDATE
-- [A]
START TRANSACTION;
SELECT * FROM corrales WHERE id = 1 FOR UPDATE;
-- [B]
CALL sp_trasladar_animales_corral(1, 2, 5);              -- se queda esperando
-- [A]
COMMIT;                                                  -- en ese momento B termina

-- Devolver los animales al corral 1:
CALL sp_trasladar_animales_corral(2, 1, 10);

USE medicitas_ips;

DROP TABLE IF EXISTS program_alerts;
DROP TABLE IF EXISTS control_measurements;
DROP TABLE IF EXISTS program_controls;
DROP TABLE IF EXISTS program_enrollments;
DROP TABLE IF EXISTS program_goals;


-- primera tabla: program_goals


CREATE TABLE program_goals(
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    program ENUM('HIPERTENCION', 'DIABETES') NOT NULL
    indicator ENUM('PRESION_SISTOLICA','PRESION_DIASTOLICA','GLUCOSA_AYUNAS','HBA1C','IMC','COLESTEROL_LDL') NOT NULL,
    min_value DECIMAL(6,2) NULL,
    max_value DECIMAL(6,2) NULL,
    UNIQUE (program, indicator),
    CHECK (min_value IS NOT NULL OR max_value IS NOT NULL),
    CHECK (min_value IS NULL OR max_value IS NULL OR max_value > min_value)
);

-- Segunda tabla: program_enrollments

CREATE TABLE program_enrollments (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    patient_id BIGINT NOT NULL,
    program ENUM('HIPERTENSION','DIABETES') NOT NULL,
    doctor_id BIGINT NOT NULL,
    enrolled_on DATE NOT NULL,
    control_interval_days SMALLINT NOT NULL CHECK (control_interval_days IN (30, 60, 90)),
    status ENUM('ACTIVA','EGRESADA') NOT NULL DEFAULT 'ACTIVA',
    discharged_on DATE NULL,
    discharge_reason ENUM('TRASLADO','DECISION_PROPIA','FALLECIMIENTO') NULL,
    UNIQUE (patient_id, program),
    CHECK ((status = 'EGRESADA') = (discharged_on IS NOT NULL AND discharge_reason IS NOT NULL)),
    CHECK (discharged_on IS NULL OR discharged_on >= enrolled_on),
    FOREIGN KEY (patient_id) REFERENCES patients(id),
    FOREIGN KEY (doctor_id) REFERENCES doctors(id)
);

-- tercera tabla: program_controls
CREATE TABLE program_controls (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    enrollment_id BIGINT NOT NULL,
    control_type ENUM('ENFERMERIA','MEDICINA') NOT NULL,
    scheduled_date DATE NOT NULL,
    status ENUM('PROGRAMADO','REALIZADO','INCUMPLIDO','CANCELADO') NOT NULL DEFAULT 'PROGRAMADO',
    performed_at DATETIME NULL,
    attention_id BIGINT NULL UNIQUE,
    notes VARCHAR(300) NULL,
    UNIQUE (enrollment_id, scheduled_date),
    CHECK ((status = 'REALIZADO') = (performed_at IS NOT NULL)),
    CHECK (attention_id IS NULL OR control_type = 'MEDICINA'),
    FOREIGN KEY (enrollment_id) REFERENCES program_enrollments(id),
    FOREIGN KEY (attention_id) REFERENCES attentions(id)
);

-- Cuarta tabla: control_measurements

CREATE TABLE control_measurements (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    control_id BIGINT NOT NULL,
    indicator ENUM('PRESION_SISTOLICA','PRESION_DIASTOLICA','GLUCOSA_AYUNAS','HBA1C','IMC','COLESTEROL_LDL') NOT NULL,
    value DECIMAL(6,2) NOT NULL CHECK (value > 0),
    UNIQUE (control_id, indicator),
    FOREIGN KEY (control_id) REFERENCES program_controls(id)
);


-- Quinta tabla: program_alerts

CREATE TABLE program_alerts (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    enrollment_id BIGINT NOT NULL,
    alert_type ENUM('FUERA_DE_META','SIN_CONTROL') NOT NULL,
    measurement_id BIGINT NULL UNIQUE,
    alert_at DATETIME NOT NULL,
    detail VARCHAR(300) NOT NULL,
    status ENUM('ABIERTA','GESTIONADA') NOT NULL DEFAULT 'ABIERTA',
    managed_at DATETIME NULL,
    management_note VARCHAR(300) NULL,
    CHECK ((alert_type = 'FUERA_DE_META') = (measurement_id IS NOT NULL)),
    CHECK ((status = 'GESTIONADA') = (managed_at IS NOT NULL)),
    FOREIGN KEY (enrollment_id) REFERENCES program_enrollments(id),
    FOREIGN KEY (measurement_id) REFERENCES control_measurements(id)
);






/* =====================================================================
   2. DML · datos semilla
   ===================================================================== */

-- 2.1 Búsqueda activa: diagnósticos secundarios en atenciones que ya existen
--     (único cambio permitido en tablas existentes).
--     Sophie Martin (paciente 15) toma antihipertensivos: I10 en su atención 98 (2026-11-12).
--     Juliana Rey (paciente 20): E11 en su atención 92 (2026-11-09).
INSERT INTO attention_diagnoses (attention_id, cie10_code_id, is_primary)
SELECT 98, id, NULL FROM cie10_codes WHERE code = 'I10';
INSERT INTO attention_diagnoses (attention_id, cie10_code_id, is_primary)
SELECT 92, id, NULL FROM cie10_codes WHERE code = 'E11';

-- 2.2 Metas aprobadas por el comité (las 10 de la entrevista, tal cual)
INSERT INTO program_goals (program, indicator, min_value, max_value) VALUES
('HIPERTENSION', 'PRESION_SISTOLICA',  NULL,  139.00),
('HIPERTENSION', 'PRESION_DIASTOLICA', NULL,   89.00),
('HIPERTENSION', 'IMC',               18.50,   24.90),
('HIPERTENSION', 'COLESTEROL_LDL',     NULL,  129.00),
('DIABETES',     'GLUCOSA_AYUNAS',    80.00,  130.00),
('DIABETES',     'HBA1C',              NULL,    6.90),
('DIABETES',     'PRESION_SISTOLICA',  NULL,  139.00),
('DIABETES',     'PRESION_DIASTOLICA', NULL,   89.00),
('DIABETES',     'IMC',               18.50,   24.90),
('DIABETES',     'COLESTEROL_LDL',     NULL,   99.00);

-- 2.3 Inscripciones. Cada paciente tiene su diagnóstico en una atención de esa fecha o anterior.
INSERT INTO program_enrollments
    (patient_id, program, doctor_id, enrolled_on, control_interval_days, status, discharged_on, discharge_reason)
VALUES
(1,  'HIPERTENSION', 1, '2026-09-07', 30, 'ACTIVA',   NULL,         NULL),            -- 1  Rosa: en los dos programas
(1,  'DIABETES',     1, '2026-10-05', 60, 'ACTIVA',   NULL,         NULL),            -- 2  Rosa
(4,  'HIPERTENSION', 3, '2026-09-08', 30, 'ACTIVA',   NULL,         NULL),            -- 3  Gustavo: atrasado con controles
(5,  'DIABETES',     4, '2026-10-12', 30, 'ACTIVA',   NULL,         NULL),            -- 4  Martha
(5,  'HIPERTENSION', 4, '2026-10-12', 60, 'ACTIVA',   NULL,         NULL),            -- 5  Martha
(9,  'HIPERTENSION', 3, '2026-09-14', 30, 'ACTIVA',   NULL,         NULL),            -- 6  Ernesto: su última presión viene de una consulta
(13, 'DIABETES',     1, '2026-09-04', 60, 'ACTIVA',   NULL,         NULL),            -- 7  Gloria: nunca ha tenido un control realizado
(18, 'DIABETES',     5, '2026-09-09', 90, 'EGRESADA', '2026-11-20', 'TRASLADO'),      -- 8  Fabio: egresado
(21, 'HIPERTENSION', 3, '2026-09-09', 60, 'EGRESADA', '2026-11-15', 'FALLECIMIENTO'), -- 9  Yorman: falleció
(24, 'HIPERTENSION', 1, '2026-09-11', 90, 'ACTIVA',   NULL,         NULL),            -- 10 Natalia: al día
(8,  'HIPERTENSION', 3, '2026-11-23', 30, 'ACTIVA',   NULL,         NULL);            -- 11 María Fernanda: recién inscrita

-- 2.4 Controles: los 4 estados, MEDICINA enlazado con atención y PROGRAMADO en diciembre
INSERT INTO program_controls
    (enrollment_id, control_type, scheduled_date, status, performed_at, attention_id, notes)
VALUES
(1,  'ENFERMERIA', '2026-10-07', 'REALIZADO',  '2026-10-07 08:30:00', NULL, 'Primer control'),           -- 1
(1,  'MEDICINA',   '2026-11-09', 'REALIZADO',  '2026-11-09 09:00:00', 90,   'Control en consulta'),      -- 2
(1,  'ENFERMERIA', '2026-12-09', 'PROGRAMADO', NULL,                  NULL, NULL),                       -- 3
(2,  'MEDICINA',   '2026-11-18', 'REALIZADO',  '2026-11-18 10:00:00', 102,  'Control en consulta'),      -- 4
(2,  'ENFERMERIA', '2027-01-17', 'PROGRAMADO', NULL,                  NULL, NULL),                       -- 5
(3,  'ENFERMERIA', '2026-10-08', 'REALIZADO',  '2026-10-08 08:00:00', NULL, NULL),                       -- 6
(3,  'ENFERMERIA', '2026-11-08', 'INCUMPLIDO', NULL,                  NULL, 'No asistió'),               -- 7
(3,  'ENFERMERIA', '2026-12-03', 'PROGRAMADO', NULL,                  NULL, NULL),                       -- 8
(4,  'ENFERMERIA', '2026-11-11', 'REALIZADO',  '2026-11-11 07:30:00', NULL, NULL),                       -- 9
(4,  'ENFERMERIA', '2026-11-25', 'PROGRAMADO', NULL,                  NULL, NULL),                       -- 10 vencido
(5,  'ENFERMERIA', '2026-11-11', 'REALIZADO',  '2026-11-11 07:45:00', NULL, NULL),                       -- 11
(5,  'ENFERMERIA', '2026-10-20', 'CANCELADO',  NULL,                  NULL, 'Paciente de viaje'),        -- 12
(6,  'ENFERMERIA', '2026-10-15', 'REALIZADO',  '2026-10-15 08:15:00', NULL, NULL),                       -- 13
(6,  'ENFERMERIA', '2026-11-10', 'REALIZADO',  '2026-11-10 08:20:00', NULL, NULL),                       -- 14
(6,  'ENFERMERIA', '2026-12-10', 'PROGRAMADO', NULL,                  NULL, NULL),                       -- 15
(7,  'ENFERMERIA', '2026-10-15', 'INCUMPLIDO', NULL,                  NULL, 'No contestó'),              -- 16
(7,  'ENFERMERIA', '2026-11-20', 'PROGRAMADO', NULL,                  NULL, NULL),                       -- 17 vencido
(8,  'ENFERMERIA', '2026-10-09', 'REALIZADO',  '2026-10-09 09:00:00', NULL, NULL),                       -- 18
(8,  'ENFERMERIA', '2026-11-10', 'CANCELADO',  NULL,                  NULL, 'Traslado a otra IPS'),      -- 19
(9,  'ENFERMERIA', '2026-10-09', 'REALIZADO',  '2026-10-09 09:30:00', NULL, NULL),                       -- 20
(10, 'ENFERMERIA', '2026-11-28', 'REALIZADO',  '2026-11-28 09:00:00', NULL, NULL),                       -- 21
(11, 'ENFERMERIA', '2026-12-23', 'PROGRAMADO', NULL,                  NULL, NULL);                       -- 22

-- 2.5 Mediciones (todas de controles REALIZADO). Las que salen de meta van marcadas con ✗.
INSERT INTO control_measurements (control_id, indicator, value) VALUES
(1,  'PRESION_SISTOLICA', 135),  (1,  'PRESION_DIASTOLICA', 85),  (1,  'IMC', 26.10),           -- ✗ IMC   (id 1-3)
(2,  'PRESION_SISTOLICA', 148),  (2,  'PRESION_DIASTOLICA', 92),                                -- ✗ ✗     (id 4-5)
(2,  'COLESTEROL_LDL', 120),     (2,  'GLUCOSA_AYUNAS', 140),                                   -- glucosa sin meta en HTA (id 6-7)
(4,  'GLUCOSA_AYUNAS', 128),     (4,  'HBA1C', 7.40),                                           -- ✗ HbA1c (id 8-9)
(4,  'PRESION_SISTOLICA', 132),  (4,  'COLESTEROL_LDL', 110),                                   -- ✗ LDL   (id 10-11)
(6,  'PRESION_SISTOLICA', 152),  (6,  'PRESION_DIASTOLICA', 95),                                -- ✗ ✗     (id 12-13)
(9,  'GLUCOSA_AYUNAS', 75),      (9,  'HBA1C', 6.50),  (9, 'IMC', 24.90),                       -- ✗ glucosa (bajo el mínimo) (id 14-16)
(11, 'PRESION_SISTOLICA', 139),  (11, 'PRESION_DIASTOLICA', 89), (11, 'COLESTEROL_LDL', 135),   -- en el límite; ✗ LDL (id 17-19)
(13, 'PRESION_SISTOLICA', 145),                                                                 -- ✗       (id 20)
(14, 'PRESION_SISTOLICA', 142),  (14, 'PRESION_DIASTOLICA', 88),                                -- ✗ sistólica (id 21-22)
(18, 'GLUCOSA_AYUNAS', 160),                                                                    -- ✗       (id 23)
(20, 'PRESION_SISTOLICA', 130),                                                                 --         (id 24)
(21, 'PRESION_SISTOLICA', 128),  (21, 'PRESION_DIASTOLICA', 80), (21, 'IMC', 23.50);            --         (id 25-27)

-- 2.6 Alertas: una FUERA_DE_META por cada medición ✗ (el trigger aún no existe) y una SIN_CONTROL
INSERT INTO program_alerts
    (enrollment_id, alert_type, measurement_id, alert_at, detail, status, managed_at, management_note)
VALUES
(1, 'FUERA_DE_META', 3,  '2026-10-07 08:30:00', 'IMC = 26.10; meta 18.50 a 24.90',          'GESTIONADA', '2026-10-08 10:00:00', 'Se remite a nutrición'),
(1, 'FUERA_DE_META', 4,  '2026-11-09 09:00:00', 'PRESION_SISTOLICA = 148.00; meta máx. 139', 'ABIERTA',    NULL, NULL),
(1, 'FUERA_DE_META', 5,  '2026-11-09 09:00:00', 'PRESION_DIASTOLICA = 92.00; meta máx. 89',  'ABIERTA',    NULL, NULL),
(2, 'FUERA_DE_META', 9,  '2026-11-18 10:00:00', 'HBA1C = 7.40; meta máx. 6.90',              'ABIERTA',    NULL, NULL),
(2, 'FUERA_DE_META', 11, '2026-11-18 10:00:00', 'COLESTEROL_LDL = 110.00; meta máx. 99',     'ABIERTA',    NULL, NULL),
(3, 'FUERA_DE_META', 12, '2026-10-08 08:00:00', 'PRESION_SISTOLICA = 152.00; meta máx. 139', 'GESTIONADA', '2026-10-09 09:00:00', 'Se llamó; cita con su médico'),
(3, 'FUERA_DE_META', 13, '2026-10-08 08:00:00', 'PRESION_DIASTOLICA = 95.00; meta máx. 89',  'GESTIONADA', '2026-10-09 09:00:00', 'Se llamó; cita con su médico'),
(4, 'FUERA_DE_META', 14, '2026-11-11 07:30:00', 'GLUCOSA_AYUNAS = 75.00; meta 80 a 130',     'ABIERTA',    NULL, NULL),
(5, 'FUERA_DE_META', 19, '2026-11-11 07:45:00', 'COLESTEROL_LDL = 135.00; meta máx. 129',    'ABIERTA',    NULL, NULL),
(6, 'FUERA_DE_META', 20, '2026-10-15 08:15:00', 'PRESION_SISTOLICA = 145.00; meta máx. 139', 'GESTIONADA', '2026-10-16 11:00:00', 'Ajuste de medicamento'),
(6, 'FUERA_DE_META', 21, '2026-11-10 08:20:00', 'PRESION_SISTOLICA = 142.00; meta máx. 139', 'ABIERTA',    NULL, NULL),
(8, 'FUERA_DE_META', 23, '2026-10-09 09:00:00', 'GLUCOSA_AYUNAS = 160.00; meta 80 a 130',    'GESTIONADA', '2026-10-10 08:00:00', 'Educación en dieta'),
(3, 'SIN_CONTROL',   NULL, '2026-11-15 06:00:00', '38 días sin control; intervalo 30',       'ABIERTA',    NULL, NULL);

-- 2.7 UPDATE con su SELECT previo: Luz Dary gestiona la alerta de sistólica de Rosa
SELECT id, alert_type, detail, status, managed_at FROM program_alerts WHERE id = 2;
UPDATE program_alerts
SET status = 'GESTIONADA', managed_at = '2026-11-10 15:00:00', management_note = 'Se llamó; control médico en 15 días'
WHERE id = 2;
SELECT id, alert_type, detail, status, managed_at FROM program_alerts WHERE id = 2;

-- 2.8 Errores provocados
-- ⚠️ ESPERADO: ERROR 1062 (23000): Duplicate entry '1-HIPERTENSION' for key 'program_enrollments.patient_id'
INSERT INTO program_enrollments (patient_id, program, doctor_id, enrolled_on, control_interval_days)
VALUES (1, 'HIPERTENSION', 3, '2026-11-01', 30);

-- ⚠️ ESPERADO: ERROR 3819 (HY000): Check constraint 'program_enrollments_chk_1' is violated. (intervalo de 45 días)
INSERT INTO program_enrollments (patient_id, program, doctor_id, enrolled_on, control_interval_days)
VALUES (23, 'HIPERTENSION', 3, '2026-11-25', 45);

-- ⚠️ ESPERADO: ERROR 3819 (HY000): Check constraint 'program_controls_chk_1' is violated. (REALIZADO sin fecha de realización)
INSERT INTO program_controls (enrollment_id, control_type, scheduled_date, status, performed_at)
VALUES (10, 'ENFERMERIA', '2026-12-28', 'REALIZADO', NULL);

-- ⚠️ ESPERADO: ERROR 3819 (HY000): Check constraint 'control_measurements_chk_1' is violated. (valor 0)
INSERT INTO control_measurements (control_id, indicator, value) VALUES (21, 'COLESTEROL_LDL', 0);

-- ⚠️ ESPERADO: ERROR 1062 (23000): Duplicate entry '21-PRESION_SISTOLICA' for key 'control_measurements.control_id'
INSERT INTO control_measurements (control_id, indicator, value) VALUES (21, 'PRESION_SISTOLICA', 125);

-- ⚠️ ESPERADO: ERROR 3819 (HY000): Check constraint 'program_alerts_chk_1' is violated. (FUERA_DE_META sin medición)
INSERT INTO program_alerts (enrollment_id, alert_type, measurement_id, alert_at, detail)
VALUES (1, 'FUERA_DE_META', NULL, '2026-11-30 08:00:00', 'Sin medición');






-- C1. Negocio: controles de diciembre de 2026 que siguen PROGRAMADO, para llamar a confirmar.
--     Técnica: JOIN control → inscripción → paciente y médico; LEFT JOIN al teléfono principal
--     (la condición is_primary va en el ON para que el control salga aunque no haya teléfono).
SELECT
    pc.scheduled_date                      AS fecha_control,
    CONCAT(p.first_name, ' ', p.last_name) AS paciente,
    ph.phone_number                        AS telefono_principal,
    pe.program                             AS programa,
    pc.control_type                        AS tipo_control,
    CONCAT(d.first_name, ' ', d.last_name) AS medico_tratante
FROM program_controls pc
JOIN program_enrollments pe ON pe.id = pc.enrollment_id
JOIN patients p             ON p.id  = pe.patient_id
JOIN doctors d              ON d.id  = pe.doctor_id
LEFT JOIN patient_phones ph ON ph.patient_id = p.id AND ph.is_primary = TRUE
WHERE pc.status = 'PROGRAMADO'
  AND pc.scheduled_date >= '2026-12-01'
  AND pc.scheduled_date <  '2027-01-01'
ORDER BY fecha_control, paciente;



-- C2. Negocio: mediciones de controles realizados en noviembre de 2026 que quedaron fuera de la meta.
--     Técnica: INNER JOIN con program_goals por programa E indicador (si no hay meta, la fila no sale);
--     cada límite se compara solo si existe (IS NOT NULL), y los límites cuentan como "en meta".
SELECT
    DATE(pc.performed_at)                  AS fecha,
    CONCAT(p.first_name, ' ', p.last_name) AS paciente,
    pe.program                             AS programa,
    cm.indicator                           AS indicador,
    cm.value                               AS valor,
    g.min_value                            AS meta_minima,
    g.max_value                            AS meta_maxima
FROM control_measurements cm
JOIN program_controls pc    ON pc.id = cm.control_id
JOIN program_enrollments pe ON pe.id = pc.enrollment_id
JOIN patients p             ON p.id  = pe.patient_id
JOIN program_goals g        ON g.program = pe.program AND g.indicator = cm.indicator
WHERE pc.status = 'REALIZADO'
  AND pc.performed_at >= '2026-11-01'
  AND pc.performed_at <  '2026-12-01'
  AND ( (g.min_value IS NOT NULL AND cm.value < g.min_value)
     OR (g.max_value IS NOT NULL AND cm.value > g.max_value) )
ORDER BY fecha, paciente, indicador;



-- C3. Negocio: cumplimiento de controles por médico tratante (controles con fecha hasta el corte, sin cancelados).
--     Técnica: GROUP BY por médico; SUM de condiciones para contar realizados y no realizados
--     (INCUMPLIDO o PROGRAMADO vencido); porcentaje con ROUND(…, 2).
SELECT
    CONCAT(d.first_name, ' ', d.last_name)                       AS medico_tratante,
    COUNT(*)                                                     AS controles_debidos,
    SUM(pc.status = 'REALIZADO')                                 AS realizados,
    SUM(pc.status IN ('INCUMPLIDO', 'PROGRAMADO'))               AS no_realizados,
    ROUND(100 * SUM(pc.status = 'REALIZADO') / COUNT(*), 2)      AS porcentaje_cumplimiento
FROM program_controls pc
JOIN program_enrollments pe ON pe.id = pc.enrollment_id
JOIN doctors d              ON d.id  = pe.doctor_id
WHERE pc.scheduled_date <= '2026-11-30'
  AND pc.status <> 'CANCELADO'
GROUP BY d.id, d.first_name, d.last_name
ORDER BY porcentaje_cumplimiento ASC, medico_tratante;






-- C4. Negocio: pacientes con I10 o E11 confirmado que nunca entraron al programa que les corresponde
--     (una inscripción egresada cuenta como "ya inscrito").
--     Técnica: NOT EXISTS correlacionado por paciente y programa; el programa sale de un CASE sobre el código;
--     MAX de la fecha para la atención más reciente con ese diagnóstico.
SELECT
    CONCAT(dt.code, ' ', p.document_number)               AS documento,
    CONCAT(p.first_name, ' ', p.last_name)                AS paciente,
    CASE c.code WHEN 'I10' THEN 'HIPERTENSION' ELSE 'DIABETES' END AS programa_sugerido,
    MAX(DATE(at.started_at))                              AS ultimo_diagnostico
FROM attention_diagnoses ad
JOIN cie10_codes c     ON c.id  = ad.cie10_code_id
JOIN attentions at     ON at.id = ad.attention_id
JOIN appointments a    ON a.id  = at.appointment_id
JOIN patients p        ON p.id  = a.patient_id
JOIN document_types dt ON dt.id = p.document_type_id
WHERE c.code IN ('I10', 'E11')
  AND NOT EXISTS (
      SELECT 1
      FROM program_enrollments pe
      WHERE pe.patient_id = p.id
        AND pe.program = CASE c.code WHEN 'I10' THEN 'HIPERTENSION' ELSE 'DIABETES' END
  )
GROUP BY p.id, dt.code, p.document_number, p.first_name, p.last_name, c.code
ORDER BY paciente, programa_sugerido;








-- C5. Negocio: inscripciones activas atrasadas (más días sin control que su intervalo).
--     Técnica: subconsulta en el FROM que calcula el último control realizado de cada inscripción
--     (LEFT JOIN para que salgan las que nunca tuvieron uno) y COALESCE con la fecha de inscripción.
SELECT
    t.paciente,
    t.programa,
    t.intervalo_dias,
    t.ultimo_control,
    t.dias_sin_control,
    t.dias_sin_control - t.intervalo_dias AS dias_de_atraso
FROM (
    SELECT
        CONCAT(p.first_name, ' ', p.last_name) AS paciente,
        pe.program                             AS programa,
        pe.control_interval_days               AS intervalo_dias,
        u.ultimo                               AS ultimo_control,
        DATEDIFF('2026-11-30', COALESCE(u.ultimo, pe.enrolled_on)) AS dias_sin_control
    FROM program_enrollments pe
    JOIN patients p ON p.id = pe.patient_id
    LEFT JOIN (
        SELECT enrollment_id, MAX(DATE(performed_at)) AS ultimo
        FROM program_controls
        WHERE status = 'REALIZADO' AND performed_at < '2026-12-01'
        GROUP BY enrollment_id
    ) u ON u.enrollment_id = pe.id
    WHERE pe.status = 'ACTIVA'
) t
WHERE t.dias_sin_control > t.intervalo_dias
ORDER BY dias_de_atraso DESC, t.paciente;




-- C6. ⭐ Bonificación. Negocio: última presión sistólica de cada inscrito activo en hipertensión,
--     venga de un control del programa o de los signos vitales de una consulta.
--     Técnica: CTE "tomas" que une (UNION ALL) las dos fuentes con su origen; ROW_NUMBER() por paciente
--     ordenado por fecha descendente para quedarse con la más reciente; JOIN con la meta del programa.
WITH tomas AS (
    SELECT pe.patient_id, pc.performed_at AS tomada, 'PROGRAMA' AS origen, cm.value AS sistolica
    FROM control_measurements cm
    JOIN program_controls pc    ON pc.id = cm.control_id
    JOIN program_enrollments pe ON pe.id = pc.enrollment_id
    WHERE cm.indicator = 'PRESION_SISTOLICA'
      AND pc.status = 'REALIZADO'
      AND pc.performed_at < '2026-12-01'
    UNION ALL
    SELECT a.patient_id, vs.measured_at, 'CONSULTA', vs.systolic_bp
    FROM vital_signs vs
    JOIN attentions at  ON at.id = vs.attention_id
    JOIN appointments a ON a.id  = at.appointment_id
    WHERE vs.measured_at < '2026-12-01'
),
ultima AS (
    SELECT t.*, ROW_NUMBER() OVER (PARTITION BY t.patient_id ORDER BY t.tomada DESC) AS n
    FROM tomas t
)
SELECT
    CONCAT(p.first_name, ' ', p.last_name) AS paciente,
    u.tomada                               AS ultima_toma,
    u.origen,
    u.sistolica,
    g.max_value                            AS meta_maxima,
    CASE WHEN u.sistolica > g.max_value THEN 'FUERA_DE_META' ELSE 'EN_META' END AS estado
FROM program_enrollments pe
JOIN patients p      ON p.id = pe.patient_id
JOIN ultima u        ON u.patient_id = pe.patient_id AND u.n = 1
JOIN program_goals g ON g.program = 'HIPERTENSION' AND g.indicator = 'PRESION_SISTOLICA'
WHERE pe.program = 'HIPERTENSION'
  AND pe.status = 'ACTIVA'
ORDER BY (estado = 'FUERA_DE_META') DESC, u.sistolica DESC, paciente;





-- ---------------------------------------------------------------------
-- 4.1 Función fn_dias_sin_control(p_inscripcion, p_fecha)
--     NOT DETERMINISTIC + READS SQL DATA: lee program_enrollments y program_controls,
--     y con los mismos parámetros puede dar otro resultado si se registra un control nuevo.
-- ---------------------------------------------------------------------
DROP FUNCTION IF EXISTS fn_dias_sin_control;

DELIMITER $$

CREATE FUNCTION fn_dias_sin_control(p_inscripcion BIGINT, p_fecha DATE)
RETURNS INT
NOT DETERMINISTIC
READS SQL DATA
BEGIN
    DECLARE v_inscrita DATE;
    DECLARE v_ultimo DATE;

    SELECT enrolled_on INTO v_inscrita
    FROM program_enrollments
    WHERE id = p_inscripcion;

    IF v_inscrita IS NULL THEN
        RETURN NULL;                      -- la inscripción no existe
    END IF;

    SELECT MAX(DATE(performed_at)) INTO v_ultimo
    FROM program_controls
    WHERE enrollment_id = p_inscripcion
      AND status = 'REALIZADO'
      AND DATE(performed_at) <= p_fecha;  -- los controles posteriores a la fecha no cuentan

    RETURN DATEDIFF(p_fecha, COALESCE(v_ultimo, v_inscrita));
END $$

DELIMITER ;

-- Pruebas
SELECT fn_dias_sin_control(3,  '2026-11-30') AS atrasado;           -- 53: Gustavo, último control 2026-10-08, intervalo 30
SELECT fn_dias_sin_control(7,  '2026-11-30') AS nunca_controlado;   -- 87: Gloria, cuenta desde la inscripción (2026-09-04)
SELECT fn_dias_sin_control(10, '2026-11-30') AS al_dia;             -- 2: Natalia, último control 2026-11-28
SELECT fn_dias_sin_control(6,  '2026-11-01') AS fecha_anterior;     -- 17: Ernesto; el control del 10-nov no cuenta, toma el del 15-oct
SELECT fn_dias_sin_control(999, '2026-11-30') AS no_existe;         -- NULL



-- ---------------------------------------------------------------------
-- 4.2 Procedimiento sp_inscribir_paciente_cronico
--     "Paciente activo": la tabla patients no tiene columna de estado y no se puede modificar,
--     así que se considera inactivo a quien tenga una inscripción egresada por FALLECIMIENTO.
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_inscribir_paciente_cronico;

DELIMITER $$

CREATE PROCEDURE sp_inscribir_paciente_cronico(
    IN p_paciente BIGINT,
    IN p_programa VARCHAR(20),
    IN p_medico BIGINT,
    IN p_fecha DATE,
    IN p_intervalo_dias INT,
    OUT p_inscripcion_id BIGINT
)
BEGIN
    DECLARE v_codigo VARCHAR(7);

    -- Si algo falla dentro de la transacción, se deshace todo y se muestra el error original.
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    SET p_inscripcion_id = NULL;

    -- 1. El programa existe
    IF p_programa IS NULL OR p_programa NOT IN ('HIPERTENSION', 'DIABETES') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El programa no existe: use HIPERTENSION o DIABETES';
    END IF;

    -- 2. Intervalo de 30, 60 o 90 días
    IF p_intervalo_dias IS NULL OR p_intervalo_dias NOT IN (30, 60, 90) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El intervalo de control debe ser de 30, 60 o 90 días';
    END IF;

    -- 3. Paciente existe y está activo
    IF NOT EXISTS (SELECT 1 FROM patients WHERE id = p_paciente) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El paciente no existe';
    END IF;
    IF EXISTS (SELECT 1 FROM program_enrollments
               WHERE patient_id = p_paciente AND discharge_reason = 'FALLECIMIENTO') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El paciente no está activo (fallecido)';
    END IF;

    -- 4. Médico tratante existe y está activo
    IF NOT EXISTS (SELECT 1 FROM doctors WHERE id = p_medico AND is_active = TRUE) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El médico tratante no existe o no está activo';
    END IF;

    -- 5. Diagnóstico del programa confirmado en una atención de esa fecha o anterior
    SET v_codigo = IF(p_programa = 'HIPERTENSION', 'I10', 'E11');
    IF NOT EXISTS (
        SELECT 1
        FROM attention_diagnoses ad
        JOIN cie10_codes c  ON c.id  = ad.cie10_code_id
        JOIN attentions at  ON at.id = ad.attention_id
        JOIN appointments a ON a.id  = at.appointment_id
        WHERE a.patient_id = p_paciente
          AND c.code = v_codigo
          AND DATE(at.started_at) <= p_fecha
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El paciente no tiene el diagnóstico del programa confirmado en una atención de esa fecha o anterior';
    END IF;

    -- 6. No está ya inscrito en ese programa (también lo protege el UNIQUE)
    IF EXISTS (SELECT 1 FROM program_enrollments WHERE patient_id = p_paciente AND program = p_programa) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El paciente ya está inscrito en ese programa';
    END IF;

    -- Todo o nada: inscripción + primer control de enfermería
    START TRANSACTION;

    INSERT INTO program_enrollments (patient_id, program, doctor_id, enrolled_on, control_interval_days)
    VALUES (p_paciente, p_programa, p_medico, p_fecha, p_intervalo_dias);
    SET p_inscripcion_id = LAST_INSERT_ID();

    INSERT INTO program_controls (enrollment_id, control_type, scheduled_date, status)
    VALUES (p_inscripcion_id, 'ENFERMERIA', DATE_ADD(p_fecha, INTERVAL p_intervalo_dias DAY), 'PROGRAMADO');

    COMMIT;
END $$

DELIMITER ;

-- Prueba que funciona: Oscar (paciente 23) tiene I10 en su atención del 2026-11-23
CALL sp_inscribir_paciente_cronico(23, 'HIPERTENSION', 3, '2026-11-30', 30, @nueva);
SELECT @nueva AS inscripcion_creada;
SELECT id, patient_id, program, doctor_id, enrolled_on, control_interval_days, status
FROM program_enrollments WHERE id = @nueva;                               -- 1 fila ACTIVA
SELECT id, enrollment_id, control_type, scheduled_date, status
FROM program_controls WHERE enrollment_id = @nueva;                       -- 1 control ENFERMERIA el 2026-12-30

-- ⚠️ ESPERADO: ERROR 1644 (45000): El programa no existe: use HIPERTENSION o DIABETES
CALL sp_inscribir_paciente_cronico(3, 'ASMA', 1, '2026-11-30', 30, @x);
-- ⚠️ ESPERADO: ERROR 1644 (45000): El intervalo de control debe ser de 30, 60 o 90 días
CALL sp_inscribir_paciente_cronico(3, 'DIABETES', 1, '2026-11-30', 45, @x);
-- ⚠️ ESPERADO: ERROR 1644 (45000): El paciente no existe
CALL sp_inscribir_paciente_cronico(999, 'DIABETES', 1, '2026-11-30', 30, @x);
-- ⚠️ ESPERADO: ERROR 1644 (45000): El paciente no está activo (fallecido)
CALL sp_inscribir_paciente_cronico(21, 'DIABETES', 1, '2026-11-30', 30, @x);
-- ⚠️ ESPERADO: ERROR 1644 (45000): El médico tratante no existe o no está activo   (médico 11, inactivo)
CALL sp_inscribir_paciente_cronico(3, 'DIABETES', 11, '2026-11-30', 30, @x);
-- ⚠️ ESPERADO: ERROR 1644 (45000): El paciente no tiene el diagnóstico del programa confirmado…   (Laura no tiene I10)
CALL sp_inscribir_paciente_cronico(3, 'HIPERTENSION', 1, '2026-11-30', 30, @x);
-- ⚠️ ESPERADO: ERROR 1644 (45000): El paciente no tiene el diagnóstico del programa confirmado…   (Natalia: su E11 es del 26-nov, posterior al 1-nov)
CALL sp_inscribir_paciente_cronico(24, 'DIABETES', 1, '2026-11-01', 30, @x);
-- ⚠️ ESPERADO: ERROR 1644 (45000): El paciente ya está inscrito en ese programa
CALL sp_inscribir_paciente_cronico(1, 'HIPERTENSION', 1, '2026-11-30', 30, @x);

-- No quedó nada a medias: siguen existiendo solo las 12 inscripciones (11 semilla + Oscar)
SELECT COUNT(*) AS inscripciones FROM program_enrollments;               -- 12







-- ---------------------------------------------------------------------
-- 4.2 Procedimiento sp_inscribir_paciente_cronico
--     "Paciente activo": la tabla patients no tiene columna de estado y no se puede modificar,
--     así que se considera inactivo a quien tenga una inscripción egresada por FALLECIMIENTO.
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS sp_inscribir_paciente_cronico;

DELIMITER $$

CREATE PROCEDURE sp_inscribir_paciente_cronico(
    IN p_paciente BIGINT,
    IN p_programa VARCHAR(20),
    IN p_medico BIGINT,
    IN p_fecha DATE,
    IN p_intervalo_dias INT,
    OUT p_inscripcion_id BIGINT
)
BEGIN
    DECLARE v_codigo VARCHAR(7);

    -- Si algo falla dentro de la transacción, se deshace todo y se muestra el error original.
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    SET p_inscripcion_id = NULL;

    -- 1. El programa existe
    IF p_programa IS NULL OR p_programa NOT IN ('HIPERTENSION', 'DIABETES') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El programa no existe: use HIPERTENSION o DIABETES';
    END IF;

    -- 2. Intervalo de 30, 60 o 90 días
    IF p_intervalo_dias IS NULL OR p_intervalo_dias NOT IN (30, 60, 90) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El intervalo de control debe ser de 30, 60 o 90 días';
    END IF;

    -- 3. Paciente existe y está activo
    IF NOT EXISTS (SELECT 1 FROM patients WHERE id = p_paciente) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El paciente no existe';
    END IF;
    IF EXISTS (SELECT 1 FROM program_enrollments
               WHERE patient_id = p_paciente AND discharge_reason = 'FALLECIMIENTO') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El paciente no está activo (fallecido)';
    END IF;

    -- 4. Médico tratante existe y está activo
    IF NOT EXISTS (SELECT 1 FROM doctors WHERE id = p_medico AND is_active = TRUE) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El médico tratante no existe o no está activo';
    END IF;

    -- 5. Diagnóstico del programa confirmado en una atención de esa fecha o anterior
    SET v_codigo = IF(p_programa = 'HIPERTENSION', 'I10', 'E11');
    IF NOT EXISTS (
        SELECT 1
        FROM attention_diagnoses ad
        JOIN cie10_codes c  ON c.id  = ad.cie10_code_id
        JOIN attentions at  ON at.id = ad.attention_id
        JOIN appointments a ON a.id  = at.appointment_id
        WHERE a.patient_id = p_paciente
          AND c.code = v_codigo
          AND DATE(at.started_at) <= p_fecha
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El paciente no tiene el diagnóstico del programa confirmado en una atención de esa fecha o anterior';
    END IF;

    -- 6. No está ya inscrito en ese programa (también lo protege el UNIQUE)
    IF EXISTS (SELECT 1 FROM program_enrollments WHERE patient_id = p_paciente AND program = p_programa) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El paciente ya está inscrito en ese programa';
    END IF;

    -- Todo o nada: inscripción + primer control de enfermería
    START TRANSACTION;

    INSERT INTO program_enrollments (patient_id, program, doctor_id, enrolled_on, control_interval_days)
    VALUES (p_paciente, p_programa, p_medico, p_fecha, p_intervalo_dias);
    SET p_inscripcion_id = LAST_INSERT_ID();

    INSERT INTO program_controls (enrollment_id, control_type, scheduled_date, status)
    VALUES (p_inscripcion_id, 'ENFERMERIA', DATE_ADD(p_fecha, INTERVAL p_intervalo_dias DAY), 'PROGRAMADO');

    COMMIT;
END $$

DELIMITER ;

-- Prueba que funciona: Oscar (paciente 23) tiene I10 en su atención del 2026-11-23
CALL sp_inscribir_paciente_cronico(23, 'HIPERTENSION', 3, '2026-11-30', 30, @nueva);
SELECT @nueva AS inscripcion_creada;
SELECT id, patient_id, program, doctor_id, enrolled_on, control_interval_days, status
FROM program_enrollments WHERE id = @nueva;                               -- 1 fila ACTIVA
SELECT id, enrollment_id, control_type, scheduled_date, status
FROM program_controls WHERE enrollment_id = @nueva;                       -- 1 control ENFERMERIA el 2026-12-30

-- ⚠️ ESPERADO: ERROR 1644 (45000): El programa no existe: use HIPERTENSION o DIABETES
CALL sp_inscribir_paciente_cronico(3, 'ASMA', 1, '2026-11-30', 30, @x);
-- ⚠️ ESPERADO: ERROR 1644 (45000): El intervalo de control debe ser de 30, 60 o 90 días
CALL sp_inscribir_paciente_cronico(3, 'DIABETES', 1, '2026-11-30', 45, @x);
-- ⚠️ ESPERADO: ERROR 1644 (45000): El paciente no existe
CALL sp_inscribir_paciente_cronico(999, 'DIABETES', 1, '2026-11-30', 30, @x);
-- ⚠️ ESPERADO: ERROR 1644 (45000): El paciente no está activo (fallecido)
CALL sp_inscribir_paciente_cronico(21, 'DIABETES', 1, '2026-11-30', 30, @x);
-- ⚠️ ESPERADO: ERROR 1644 (45000): El médico tratante no existe o no está activo   (médico 11, inactivo)
CALL sp_inscribir_paciente_cronico(3, 'DIABETES', 11, '2026-11-30', 30, @x);
-- ⚠️ ESPERADO: ERROR 1644 (45000): El paciente no tiene el diagnóstico del programa confirmado…   (Laura no tiene I10)
CALL sp_inscribir_paciente_cronico(3, 'HIPERTENSION', 1, '2026-11-30', 30, @x);
-- ⚠️ ESPERADO: ERROR 1644 (45000): El paciente no tiene el diagnóstico del programa confirmado…   (Natalia: su E11 es del 26-nov, posterior al 1-nov)
CALL sp_inscribir_paciente_cronico(24, 'DIABETES', 1, '2026-11-01', 30, @x);
-- ⚠️ ESPERADO: ERROR 1644 (45000): El paciente ya está inscrito en ese programa
CALL sp_inscribir_paciente_cronico(1, 'HIPERTENSION', 1, '2026-11-30', 30, @x);

-- No quedó nada a medias: siguen existiendo solo las 12 inscripciones (11 semilla + Oscar)
SELECT COUNT(*) AS inscripciones FROM program_enrollments;               -- 12






-- ---------------------------------------------------------------------
-- 4.3 Trigger trg_control_measurements_after_insert
--     Escribe en program_alerts, que es OTRA tabla; por eso no cae en el error 1442.
-- ---------------------------------------------------------------------
DROP TRIGGER IF EXISTS trg_control_measurements_after_insert;

DELIMITER $$

CREATE TRIGGER trg_control_measurements_after_insert
AFTER INSERT ON control_measurements
FOR EACH ROW
BEGIN
    DECLARE v_estado VARCHAR(20);
    DECLARE v_realizado DATETIME;
    DECLARE v_inscripcion BIGINT;
    DECLARE v_programa VARCHAR(20);
    DECLARE v_min DECIMAL(6,2);
    DECLARE v_max DECIMAL(6,2);
    DECLARE v_hay_meta INT DEFAULT 0;

    SELECT pc.status, pc.performed_at, pe.id, pe.program
    INTO v_estado, v_realizado, v_inscripcion, v_programa
    FROM program_controls pc
    JOIN program_enrollments pe ON pe.id = pc.enrollment_id
    WHERE pc.id = NEW.control_id;

    IF v_estado <> 'REALIZADO' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'No se pueden registrar mediciones en un control que no está REALIZADO';
    END IF;

    SELECT COUNT(*), MAX(min_value), MAX(max_value)
    INTO v_hay_meta, v_min, v_max
    FROM program_goals
    WHERE program = v_programa AND indicator = NEW.indicator;

    -- Sin meta en ese programa: se guarda, pero no es "fuera de meta"
    IF v_hay_meta > 0
       AND ((v_min IS NOT NULL AND NEW.value < v_min) OR (v_max IS NOT NULL AND NEW.value > v_max)) THEN
        INSERT INTO program_alerts (enrollment_id, alert_type, measurement_id, alert_at, detail)
        VALUES (v_inscripcion, 'FUERA_DE_META', NEW.id, v_realizado,
                CONCAT(NEW.indicator, ' = ', NEW.value, '; meta ',
                       IFNULL(v_min, '—'), ' a ', IFNULL(v_max, '—')));
    END IF;
END $$

DELIMITER ;

-- Pruebas
SELECT COUNT(*) AS alertas_antes FROM program_alerts;                    -- 13

-- ⚠️ ESPERADO: ERROR 1644 (45000): No se pueden registrar mediciones en un control que no está REALIZADO
INSERT INTO control_measurements (control_id, indicator, value) VALUES (3, 'PRESION_SISTOLICA', 150);

-- El control 10 (Martha, diabetes, vencido) se realiza y se registra una glucosa fuera de meta → alerta
UPDATE program_controls SET status = 'REALIZADO', performed_at = '2026-11-25 09:00:00' WHERE id = 10;
INSERT INTO control_measurements (control_id, indicator, value) VALUES (10, 'GLUCOSA_AYUNAS', 182);

-- En meta (HbA1c 6.2 ≤ 6.9) → no genera alerta
INSERT INTO control_measurements (control_id, indicator, value) VALUES (10, 'HBA1C', 6.2);

-- Glucosa en un control de HIPERTENSION (sin meta en ese programa) → se guarda, sin alerta
INSERT INTO control_measurements (control_id, indicator, value) VALUES (21, 'GLUCOSA_AYUNAS', 210);

SELECT COUNT(*) AS alertas_despues FROM program_alerts;                  -- 14: solo una nueva
SELECT id, enrollment_id, alert_type, measurement_id, alert_at, detail, status
FROM program_alerts ORDER BY id DESC LIMIT 1;                            -- la de la glucosa 182




-- ---------------------------------------------------------------------
-- 4.4 Evento evt_alertar_sin_control_diario (usa la fecha de corte, no CURDATE)
-- ---------------------------------------------------------------------
DROP EVENT IF EXISTS evt_alertar_sin_control_diario;

DELIMITER $$

CREATE EVENT evt_alertar_sin_control_diario
ON SCHEDULE EVERY 1 DAY STARTS CURRENT_TIMESTAMP + INTERVAL 2 SECOND
DO
BEGIN
    DECLARE v_corte DATE DEFAULT '2026-11-30';

    -- 1. Controles PROGRAMADO vencidos → INCUMPLIDO
    UPDATE program_controls
    SET status = 'INCUMPLIDO'
    WHERE status = 'PROGRAMADO'
      AND scheduled_date < v_corte;

    -- 2. Alerta SIN_CONTROL para cada inscripción activa atrasada, sin repetir si ya tiene una abierta
    INSERT INTO program_alerts (enrollment_id, alert_type, measurement_id, alert_at, detail)
    SELECT pe.id, 'SIN_CONTROL', NULL, TIMESTAMP(v_corte),
           CONCAT(fn_dias_sin_control(pe.id, v_corte), ' días sin control; intervalo ',
                  pe.control_interval_days)
    FROM program_enrollments pe
    WHERE pe.status = 'ACTIVA'
      AND fn_dias_sin_control(pe.id, v_corte) > pe.control_interval_days
      AND NOT EXISTS (SELECT 1 FROM program_alerts pa
                      WHERE pa.enrollment_id = pe.id
                        AND pa.alert_type = 'SIN_CONTROL'
                        AND pa.status = 'ABIERTA');
END $$

DELIMITER ;

-- Prueba: antes
SELECT id, enrollment_id, scheduled_date, status FROM program_controls WHERE id = 17;   -- PROGRAMADO (20-nov, vencido)
SELECT COUNT(*) AS sin_control_antes FROM program_alerts WHERE alert_type = 'SIN_CONTROL';  -- 1 (Gustavo)

SELECT SLEEP(4);

-- Después de la primera ejecución
SELECT id, enrollment_id, scheduled_date, status FROM program_controls WHERE id = 17;   -- INCUMPLIDO
SELECT enrollment_id, detail, status FROM program_alerts WHERE alert_type = 'SIN_CONTROL';
-- 2 filas: Gustavo (la que ya estaba, no se repite) y Gloria "87 días sin control; intervalo 60"

-- Se vuelve a disparar: el número de alertas no cambia
SELECT COUNT(*) AS total_alertas_1 FROM program_alerts;                  -- 15
ALTER EVENT evt_alertar_sin_control_diario
    ON SCHEDULE EVERY 1 DAY STARTS CURRENT_TIMESTAMP + INTERVAL 2 SECOND ENABLE;
SELECT SLEEP(4);
SELECT COUNT(*) AS total_alertas_2 FROM program_alerts;                  -- 15: no duplicó

ALTER EVENT evt_alertar_sin_control_diario DISABLE;
SELECT event_name, status, last_executed FROM information_schema.events
WHERE event_schema = 'medicita_ips' AND event_name = 'evt_alertar_sin_control_diario';  -- DISABLE






/* =====================================================================
   5. DCL · rol de enfermería del programa
   ===================================================================== */

DROP USER IF EXISTS 'enfermera_medicita'@'localhost';
DROP ROLE IF EXISTS 'rol_enfermeria_cronicos';

CREATE ROLE 'rol_enfermeria_cronicos';

-- Consultar las 5 tablas del programa (sin DELETE en ninguna; sin UPDATE en metas)
GRANT SELECT ON medicita_ips.program_goals        TO 'rol_enfermeria_cronicos';
GRANT SELECT ON medicita_ips.program_enrollments  TO 'rol_enfermeria_cronicos';
GRANT SELECT ON medicita_ips.program_controls     TO 'rol_enfermeria_cronicos';
GRANT SELECT ON medicita_ips.control_measurements TO 'rol_enfermeria_cronicos';
GRANT SELECT ON medicita_ips.program_alerts       TO 'rol_enfermeria_cronicos';

-- Programar controles y actualizar solo su estado, fecha de realización y nota
GRANT INSERT ON medicita_ips.program_controls TO 'rol_enfermeria_cronicos';
GRANT UPDATE (status, performed_at, notes) ON medicita_ips.program_controls TO 'rol_enfermeria_cronicos';

-- Registrar mediciones (la alerta la inserta el trigger con los permisos de su creador)
GRANT INSERT ON medicita_ips.control_measurements TO 'rol_enfermeria_cronicos';

-- Gestionar alertas: solo estado, fecha de gestión y nota
GRANT UPDATE (status, managed_at, management_note) ON medicita_ips.program_alerts TO 'rol_enfermeria_cronicos';

-- Inscribir solo con el procedimiento (no tiene INSERT en program_enrollments) y usar la función
GRANT EXECUTE ON PROCEDURE medicita_ips.sp_inscribir_paciente_cronico TO 'rol_enfermeria_cronicos';
GRANT EXECUTE ON FUNCTION  medicita_ips.fn_dias_sin_control           TO 'rol_enfermeria_cronicos';

-- Nombres de pacientes y médicos y teléfonos de pacientes; nada de documento, dirección ni correo
GRANT SELECT (id, first_name, last_name) ON medicita_ips.patients TO 'rol_enfermeria_cronicos';
GRANT SELECT (id, first_name, last_name) ON medicita_ips.doctors  TO 'rol_enfermeria_cronicos';
GRANT SELECT (id, patient_id, phone_number, phone_type, is_primary) ON medicita_ips.patient_phones TO 'rol_enfermeria_cronicos';

CREATE USER 'enfermera_medicita'@'localhost' IDENTIFIED BY 'Enfermera#2026';
GRANT 'rol_enfermeria_cronicos' TO 'enfermera_medicita'@'localhost';
SET DEFAULT ROLE 'rol_enfermeria_cronicos' TO 'enfermera_medicita'@'localhost';

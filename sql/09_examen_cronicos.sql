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
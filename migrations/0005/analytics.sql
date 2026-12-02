-- Gold histórica ESPORO: publicação municipal independente da Gold clínica.
-- A tabela legada fato_esporo permanece preservada; esta tabela é o read model
-- versionado do contrato v1.6, sem inferência territorial por CNES.
ALTER TABLE analytics_animal.pipeline_metadata_current
    ADD COLUMN IF NOT EXISTS unknown_age_cases BIGINT NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS unknown_date_cases BIGINT NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS unknown_breed_cases BIGINT NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS unknown_species_cases BIGINT NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS unknown_sex_cases BIGINT NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS unknown_castration_cases BIGINT NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS unavailable_dimensions TEXT[] NOT NULL DEFAULT ARRAY['NEIGHBORHOOD', 'DISTRICT'];

ALTER TABLE analytics_animal.pipeline_metadata_history
    ADD COLUMN IF NOT EXISTS unknown_age_cases BIGINT NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS unknown_date_cases BIGINT NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS unknown_breed_cases BIGINT NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS unknown_species_cases BIGINT NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS unknown_sex_cases BIGINT NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS unknown_castration_cases BIGINT NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS unavailable_dimensions TEXT[] NOT NULL DEFAULT ARRAY['NEIGHBORHOOD', 'DISTRICT'];

CREATE TABLE analytics_animal.fato_esporo_historical (
    id BIGSERIAL PRIMARY KEY,
    source_dataset VARCHAR(40) NOT NULL CHECK (source_dataset = 'ESPORO_HISTORICAL_GABRIEL'),
    geographic_level VARCHAR(20) NOT NULL DEFAULT 'MUNICIPALITY'
        CHECK (geographic_level = 'MUNICIPALITY'),
    geographic_basis VARCHAR(40) NOT NULL DEFAULT 'NOTIFICATION_MUNICIPALITY'
        CHECK (geographic_basis = 'NOTIFICATION_MUNICIPALITY'),
    notification_municipality_ibge CHAR(7),
    notification_date DATE,
    ano SMALLINT,
    mes SMALLINT,
    date_status VARCHAR(20) NOT NULL CHECK (date_status IN ('AVAILABLE', 'UNKNOWN_DATE')),
    species_code SMALLINT NOT NULL CHECK (species_code BETWEEN 0 AND 2),
    species_label VARCHAR(40) NOT NULL,
    sex_code CHAR(1) NOT NULL CHECK (sex_code IN ('F', 'M', 'i')),
    sex_label VARCHAR(40) NOT NULL,
    castration_code SMALLINT NOT NULL CHECK (castration_code BETWEEN 0 AND 2),
    castration_label VARCHAR(40) NOT NULL,
    age_band_code SMALLINT NOT NULL CHECK (age_band_code BETWEEN 0 AND 5),
    age_band VARCHAR(30) NOT NULL,
    raw_breed VARCHAR(150) NOT NULL,
    normalized_breed VARCHAR(80) NOT NULL,
    raw_cnes VARCHAR(40) NOT NULL,
    cnes_validation_status VARCHAR(30) NOT NULL
        CHECK (cnes_validation_status IN ('VALIDATED', 'IRREGULAR', 'MISSING')),
    cases_total BIGINT NOT NULL CHECK (cases_total > 0),
    batch_id VARCHAR(20) NOT NULL,
    loaded_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT fato_esporo_historical_period_valid CHECK (
        (date_status = 'UNKNOWN_DATE' AND ano IS NULL AND mes IS NULL)
        OR (date_status = 'AVAILABLE' AND ano BETWEEN 1000 AND 9999 AND mes BETWEEN 1 AND 12)
    ),
    CONSTRAINT fato_esporo_historical_municipality_valid CHECK (
        notification_municipality_ibge IS NULL
        OR notification_municipality_ibge ~ '^[0-9]{7}$'
    ),
    CONSTRAINT fato_esporo_historical_unique UNIQUE NULLS NOT DISTINCT (
        source_dataset, batch_id, notification_municipality_ibge, notification_date,
        ano, mes, date_status, species_code, species_label, sex_code, sex_label,
        castration_code, castration_label, age_band_code, age_band, raw_breed,
        normalized_breed, raw_cnes, cnes_validation_status
    )
);

CREATE INDEX idx_fato_esporo_historical_scope
    ON analytics_animal.fato_esporo_historical
        (source_dataset, notification_date, notification_municipality_ibge, species_code);

-- Gold clínica veterinária; não compartilha fatos nem lotes com a Gold histórica ESPORO.
CREATE TABLE analytics_animal.fato_clinical (
    id BIGSERIAL PRIMARY KEY,
    source_dataset VARCHAR(40) NOT NULL,
    geographic_basis VARCHAR(60) NOT NULL,
    disease_code VARCHAR(12) NOT NULL,
    ano SMALLINT,
    mes SMALLINT,
    date_status VARCHAR(20) NOT NULL CHECK (date_status IN ('AVAILABLE', 'UNKNOWN_DATE')),
    municipality_ibge CHAR(7),
    territory_basis VARCHAR(45) NOT NULL CHECK (territory_basis IN ('ANIMAL_RESIDENCE_VERIFIED', 'ANIMAL_EXPOSURE_VERIFIED', 'UNKNOWN_TERRITORY')),
    neighborhood_id VARCHAR(100),
    species_code SMALLINT NOT NULL CHECK (species_code BETWEEN 0 AND 2),
    sex_code CHAR(1) NOT NULL,
    age_band VARCHAR(30) NOT NULL,
    breed VARCHAR(150) NOT NULL,
    is_mixed_breed BOOLEAN NOT NULL,
    cases_total BIGINT NOT NULL CHECK (cases_total > 0),
    batch_id VARCHAR(20) NOT NULL,
    loaded_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT fato_clinical_period_valid CHECK (
        (date_status = 'UNKNOWN_DATE' AND ano IS NULL AND mes IS NULL)
        OR (date_status = 'AVAILABLE' AND ano BETWEEN 1000 AND 9999 AND mes BETWEEN 1 AND 12)
    ),
    CONSTRAINT fato_clinical_unknown_territory CHECK (
        (territory_basis = 'UNKNOWN_TERRITORY' AND municipality_ibge IS NULL AND neighborhood_id IS NULL)
        OR (territory_basis <> 'UNKNOWN_TERRITORY' AND municipality_ibge IS NOT NULL)
    ),
    CONSTRAINT fato_clinical_unique UNIQUE NULLS NOT DISTINCT (
        source_dataset, batch_id, disease_code, ano, mes, date_status,
        municipality_ibge, territory_basis, neighborhood_id, species_code,
        sex_code, age_band, breed, is_mixed_breed
    )
);
CREATE INDEX idx_fato_clinical_scope
    ON analytics_animal.fato_clinical (source_dataset, disease_code, ano, mes, municipality_ibge);

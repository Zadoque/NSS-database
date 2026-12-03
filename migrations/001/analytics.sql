CREATE SCHEMA analytics;
CREATE SCHEMA analytics_animal;

CREATE TABLE analytics.dim_doenca (
    codigo VARCHAR(4) PRIMARY KEY,
    nome VARCHAR(50) NOT NULL
);
CREATE TABLE analytics.dim_municipio (
    cd_mun CHAR(7) PRIMARY KEY,
    nm_mun VARCHAR(100) NOT NULL,
    cd_uf CHAR(2) NOT NULL,
    nm_uf VARCHAR(50) NOT NULL
);
CREATE TABLE analytics.dim_unidade_saude (
    cd_unidade CHAR(7) PRIMARY KEY,
    nm_unidade VARCHAR(200),
    razao_social VARCHAR(200),
    tp_unidade SMALLINT,
    cd_mun CHAR(7) REFERENCES analytics.dim_municipio(cd_mun)
);
CREATE TABLE analytics.dim_classificacao (
    codigo VARCHAR(2) PRIMARY KEY,
    descricao VARCHAR(100) NOT NULL
);
CREATE TABLE analytics.dim_evolucao (
    codigo VARCHAR(2) PRIMARY KEY,
    descricao VARCHAR(100) NOT NULL
);

INSERT INTO analytics.dim_unidade_saude (cd_unidade, nm_unidade)
VALUES ('0000000', 'Não identificado');
INSERT INTO analytics.dim_classificacao (codigo, descricao)
VALUES ('NI', 'Não informado');
INSERT INTO analytics.dim_evolucao (codigo, descricao)
VALUES ('NI', 'Não informado');

CREATE TABLE analytics.fato_casos (
    id BIGSERIAL PRIMARY KEY,
    disease_codigo VARCHAR(4) NOT NULL REFERENCES analytics.dim_doenca(codigo),
    ano SMALLINT NOT NULL,
    mes SMALLINT NOT NULL,
    cd_mun CHAR(7) NOT NULL REFERENCES analytics.dim_municipio(cd_mun),
    cd_unidade CHAR(7) NOT NULL DEFAULT '0000000' REFERENCES analytics.dim_unidade_saude(cd_unidade),
    cd_classificacao VARCHAR(2) NOT NULL DEFAULT 'NI' REFERENCES analytics.dim_classificacao(codigo),
    cd_evolucao VARCHAR(2) NOT NULL DEFAULT 'NI' REFERENCES analytics.dim_evolucao(codigo),
    cases_total INTEGER NOT NULL,
    batch_id VARCHAR(20) NOT NULL,
    loaded_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    cd_sexo VARCHAR(1) NOT NULL DEFAULT 'I',
    semana_notif INTEGER NOT NULL DEFAULT 0,
    ano_nascimento SMALLINT NOT NULL DEFAULT 0,
    age_band VARCHAR(8) NOT NULL DEFAULT 'NI',
    notification_district_id VARCHAR(80),
    notification_neighborhood_id VARCHAR(100),
    notification_territory_status VARCHAR(40) NOT NULL DEFAULT 'UNMAPPED_NOTIFICATION_UNIT',
    CONSTRAINT fato_casos_unique UNIQUE (
        disease_codigo, ano, mes, cd_mun, cd_unidade, cd_classificacao,
        cd_evolucao, cd_sexo, semana_notif, ano_nascimento, age_band,
        notification_district_id, notification_neighborhood_id,
        notification_territory_status
    )
);
CREATE INDEX idx_fato_casos_municipio_ano_mes
    ON analytics.fato_casos (cd_mun, ano, mes);
CREATE INDEX idx_fato_casos_doenca ON analytics.fato_casos (disease_codigo);
CREATE INDEX idx_fato_casos_territorio_recorte
    ON analytics.fato_casos (
        disease_codigo, ano, cd_mun, notification_district_id, cd_sexo, batch_id
    )
    INCLUDE (notification_neighborhood_id, notification_territory_status, cases_total);

CREATE TABLE analytics.reference_catalog_releases (
    catalog_id VARCHAR(100) PRIMARY KEY,
    sha256 VARCHAR(64) NOT NULL,
    reference_year SMALLINT NOT NULL,
    source_name VARCHAR(200) NOT NULL,
    source_url VARCHAR(500) NOT NULL,
    retrieved_at TIMESTAMPTZ NOT NULL,
    registered_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    content_sha256 VARCHAR(64)
);

CREATE TABLE analytics.pipeline_publications (
    disease_codigo VARCHAR(4) NOT NULL REFERENCES analytics.dim_doenca(codigo),
    ano SMALLINT NOT NULL,
    cd_mun CHAR(7) NOT NULL,
    batch_id VARCHAR(20) NOT NULL,
    source_extracted_at TIMESTAMPTZ NOT NULL,
    published_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    groups_total BIGINT NOT NULL CHECK (groups_total >= 0),
    cases_total BIGINT NOT NULL CHECK (cases_total >= 0),
    ibge_catalog_id VARCHAR(100) REFERENCES analytics.reference_catalog_releases(catalog_id),
    ibge_catalog_sha256 VARCHAR(64),
    geographic_scope_type VARCHAR(30) NOT NULL DEFAULT 'MUNICIPALITIES',
    source_rows BIGINT NOT NULL DEFAULT 0 CHECK (source_rows >= 0),
    resolved_rows BIGINT NOT NULL DEFAULT 0 CHECK (resolved_rows >= 0),
    discarded_rows BIGINT NOT NULL DEFAULT 0 CHECK (discarded_rows >= 0),
    aggregation_reduction BIGINT NOT NULL DEFAULT 0 CHECK (aggregation_reduction >= 0),
    invalid_municipality_rows BIGINT NOT NULL DEFAULT 0 CHECK (invalid_municipality_rows >= 0),
    out_of_scope_rows BIGINT NOT NULL DEFAULT 0 CHECK (out_of_scope_rows >= 0),
    uf_mismatch_rows BIGINT NOT NULL DEFAULT 0 CHECK (uf_mismatch_rows >= 0),
    geographic_scope_sha256 VARCHAR(64),
    PRIMARY KEY (disease_codigo, ano, cd_mun, batch_id)
);
CREATE INDEX idx_pipeline_publications_recorte_data
    ON analytics.pipeline_publications (disease_codigo, ano, cd_mun, source_extracted_at DESC);

CREATE TABLE analytics.pipeline_execution_metrics (
    disease_codigo VARCHAR(4) NOT NULL REFERENCES analytics.dim_doenca(codigo),
    ano SMALLINT NOT NULL,
    batch_id VARCHAR(20) NOT NULL,
    source_extracted_at TIMESTAMPTZ NOT NULL,
    published_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    geographic_scope_type VARCHAR(30) NOT NULL,
    geographic_scope_sha256 VARCHAR(64) NOT NULL,
    ibge_catalog_id VARCHAR(100),
    ibge_catalog_sha256 VARCHAR(64),
    source_rows BIGINT NOT NULL CHECK (source_rows >= 0),
    resolved_rows BIGINT NOT NULL CHECK (resolved_rows >= 0),
    discarded_rows BIGINT NOT NULL CHECK (discarded_rows >= 0),
    aggregation_reduction BIGINT NOT NULL CHECK (aggregation_reduction >= 0),
    invalid_municipality_rows BIGINT NOT NULL CHECK (invalid_municipality_rows >= 0),
    out_of_scope_rows BIGINT NOT NULL CHECK (out_of_scope_rows >= 0),
    uf_mismatch_rows BIGINT NOT NULL CHECK (uf_mismatch_rows >= 0),
    PRIMARY KEY (disease_codigo, ano, batch_id)
);
CREATE INDEX idx_pipeline_execution_metrics_recorte_data
    ON analytics.pipeline_execution_metrics (disease_codigo, ano, source_extracted_at DESC);

CREATE TABLE analytics.pipeline_current_publication (
    disease_codigo VARCHAR(4) NOT NULL REFERENCES analytics.dim_doenca(codigo),
    ano SMALLINT NOT NULL,
    cd_mun CHAR(7) NOT NULL REFERENCES analytics.dim_municipio(cd_mun),
    batch_id VARCHAR(20) NOT NULL,
    source_extracted_timestamp TIMESTAMPTZ NOT NULL,
    added_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (disease_codigo, ano, cd_mun)
);
CREATE INDEX idx_pipeline_current_publication_batch
    ON analytics.pipeline_current_publication (disease_codigo, ano, batch_id);

CREATE TABLE analytics_animal.fato_esporo (
    id BIGSERIAL PRIMARY KEY,
    data_notificacao TIMESTAMP NOT NULL,
    especie VARCHAR(20) NOT NULL,
    sexo_animal VARCHAR(20) NOT NULL,
    idade_animal VARCHAR(20) NOT NULL,
    castrado VARCHAR(20) NOT NULL
);

-- Catálogo pequeno, derivado do mesmo snapshot Gold que os fatos publicados.
-- O estado corrente tem uma linha por doença/ano; o histórico é imutável por
-- batch e permite auditar cada substituição do catálogo.
CREATE TABLE analytics.pipeline_metadata_current (
    disease_codigo VARCHAR(4) NOT NULL REFERENCES analytics.dim_doenca(codigo),
    ano SMALLINT NOT NULL,
    batch_id VARCHAR(20) NOT NULL,
    available_months SMALLINT[] NOT NULL DEFAULT '{}',
    municipality_only BOOLEAN NOT NULL,
    source_extracted_at TIMESTAMPTZ NOT NULL,
    published_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (disease_codigo, ano),
    CONSTRAINT pipeline_metadata_current_months_valid CHECK (
        cardinality(available_months) BETWEEN 0 AND 12
        AND available_months <@ ARRAY[1,2,3,4,5,6,7,8,9,10,11,12]::SMALLINT[]
    )
);

CREATE TABLE analytics.pipeline_metadata_history (
    disease_codigo VARCHAR(4) NOT NULL REFERENCES analytics.dim_doenca(codigo),
    ano SMALLINT NOT NULL,
    batch_id VARCHAR(20) NOT NULL,
    available_months SMALLINT[] NOT NULL DEFAULT '{}',
    municipality_only BOOLEAN NOT NULL,
    source_extracted_at TIMESTAMPTZ NOT NULL,
    published_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (disease_codigo, ano, batch_id),
    CONSTRAINT pipeline_metadata_history_months_valid CHECK (
        cardinality(available_months) BETWEEN 0 AND 12
        AND available_months <@ ARRAY[1,2,3,4,5,6,7,8,9,10,11,12]::SMALLINT[]
    )
);

CREATE INDEX idx_pipeline_metadata_history_recorte_data
    ON analytics.pipeline_metadata_history
        (disease_codigo, ano, published_at DESC);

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

-- Materialized veterinary metadata keeps API requests independent from fact scans.
CREATE TABLE analytics_animal.pipeline_metadata_current (
    source_dataset VARCHAR(40) PRIMARY KEY,
    batch_id VARCHAR(20) NOT NULL,
    source_extracted_at TIMESTAMPTZ NOT NULL,
    published_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    geographic_level VARCHAR(30) NOT NULL,
    geographic_basis VARCHAR(60) NOT NULL,
    total_cases BIGINT NOT NULL CHECK (total_cases >= 0),
    mapped_cases BIGINT NOT NULL CHECK (mapped_cases >= 0),
    unknown_territory_cases BIGINT NOT NULL CHECK (unknown_territory_cases >= 0),
    available_years SMALLINT[] NOT NULL DEFAULT '{}',
    publication_fingerprint VARCHAR(64) NOT NULL,
    unknown_age_cases BIGINT NOT NULL DEFAULT 0,
    unknown_date_cases BIGINT NOT NULL DEFAULT 0,
    unknown_breed_cases BIGINT NOT NULL DEFAULT 0,
    unknown_species_cases BIGINT NOT NULL DEFAULT 0,
    unknown_sex_cases BIGINT NOT NULL DEFAULT 0,
    unknown_castration_cases BIGINT NOT NULL DEFAULT 0,
    unavailable_dimensions TEXT[] NOT NULL DEFAULT ARRAY['NEIGHBORHOOD', 'DISTRICT']
);

CREATE TABLE analytics_animal.pipeline_metadata_history (
    source_dataset VARCHAR(40) NOT NULL,
    batch_id VARCHAR(20) NOT NULL,
    source_extracted_at TIMESTAMPTZ NOT NULL,
    published_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    geographic_level VARCHAR(30) NOT NULL,
    geographic_basis VARCHAR(60) NOT NULL,
    total_cases BIGINT NOT NULL CHECK (total_cases >= 0),
    mapped_cases BIGINT NOT NULL CHECK (mapped_cases >= 0),
    unknown_territory_cases BIGINT NOT NULL CHECK (unknown_territory_cases >= 0),
    available_years SMALLINT[] NOT NULL DEFAULT '{}',
    publication_fingerprint VARCHAR(64) NOT NULL,
    unknown_age_cases BIGINT NOT NULL DEFAULT 0,
    unknown_date_cases BIGINT NOT NULL DEFAULT 0,
    unknown_breed_cases BIGINT NOT NULL DEFAULT 0,
    unknown_species_cases BIGINT NOT NULL DEFAULT 0,
    unknown_sex_cases BIGINT NOT NULL DEFAULT 0,
    unknown_castration_cases BIGINT NOT NULL DEFAULT 0,
    unavailable_dimensions TEXT[] NOT NULL DEFAULT ARRAY['NEIGHBORHOOD', 'DISTRICT'],
    PRIMARY KEY (source_dataset, batch_id)
);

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

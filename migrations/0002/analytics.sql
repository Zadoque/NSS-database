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

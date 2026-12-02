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
    publication_fingerprint VARCHAR(64) NOT NULL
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
    PRIMARY KEY (source_dataset, batch_id)
);

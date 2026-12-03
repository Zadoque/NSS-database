CREATE SCHEMA institutional;

CREATE TABLE IF NOT EXISTS institutional.brand_assets (
    id UUID PRIMARY KEY,
    institution_code VARCHAR(50) NOT NULL,
    original_filename VARCHAR(240),
    object_key VARCHAR(260),
    sha256 CHAR(64),
    origin_url TEXT,
    rights_reference TEXT,
    approved_by BIGINT REFERENCES public.users(id) ON DELETE RESTRICT,
    approved_at TIMESTAMPTZ,
    status VARCHAR(20) NOT NULL CHECK (status IN ('CANDIDATE', 'APPROVED', 'RETIRED')),
    version INTEGER NOT NULL CHECK (version > 0),
    UNIQUE (institution_code, version)
);
CREATE TABLE IF NOT EXISTS institutional.about_revisions (
    id UUID PRIMARY KEY,
    revision_number INTEGER NOT NULL UNIQUE CHECK (revision_number > 0),
    content_json JSONB NOT NULL,
    created_by BIGINT NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
    published_by BIGINT REFERENCES public.users(id) ON DELETE RESTRICT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    published_at TIMESTAMPTZ,
    state VARCHAR(16) NOT NULL CHECK (state IN ('DRAFT', 'PUBLISHED', 'SUPERSEDED'))
);
CREATE TABLE IF NOT EXISTS institutional.legal_revisions (
    id UUID PRIMARY KEY,
    document_slug VARCHAR(120) NOT NULL,
    revision_number INTEGER NOT NULL CHECK (revision_number > 0),
    html TEXT NOT NULL,
    legal_approval_id VARCHAR(120) NOT NULL,
    created_by BIGINT NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
    published_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    state VARCHAR(16) NOT NULL CHECK (state IN ('PUBLISHED', 'SUPERSEDED')),
    UNIQUE (document_slug, revision_number)
);
CREATE UNIQUE INDEX IF NOT EXISTS ux_legal_current ON institutional.legal_revisions(document_slug) WHERE state='PUBLISHED';

GRANT USAGE ON SCHEMA institutional TO :"app_runtime";
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA institutional TO :"app_runtime";
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA institutional TO :"app_runtime";

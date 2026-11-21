-- Remove tokens de verificação que versões anteriores persistiam em claro.
-- O evento é preservado para auditoria, mas não pode ser reenviado sem novo fluxo.
CREATE TABLE IF NOT EXISTS messaging.email_template_versions (
    template_key VARCHAR(80) NOT NULL,
    version INTEGER NOT NULL CHECK (version > 0),
    subject_template TEXT NOT NULL,
    plain_text_template TEXT NOT NULL,
    html_template TEXT NOT NULL,
    status VARCHAR(16) NOT NULL DEFAULT 'ACTIVE' CHECK (status IN ('DRAFT','ACTIVE','RETIRED')),
    content_sha256 CHAR(64) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    activated_at TIMESTAMPTZ,
    created_by BIGINT REFERENCES public.users(id) ON DELETE RESTRICT,
    PRIMARY KEY (template_key, version)
);
CREATE UNIQUE INDEX IF NOT EXISTS ux_email_template_active
    ON messaging.email_template_versions(template_key) WHERE status = 'ACTIVE';

UPDATE messaging.outbox
SET payload = payload - 'token',
    status = CASE WHEN status = 'PENDING' THEN 'FAILED_PERMANENT' ELSE status END,
    last_error_class = 'LEGACY_CLEAR_TOKEN_REDACTED'
WHERE payload ? 'token';

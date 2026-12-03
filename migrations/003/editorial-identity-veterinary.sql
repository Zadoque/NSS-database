ALTER TABLE cms.post_revisions
    ADD COLUMN summary VARCHAR(500),
    ADD COLUMN subtitle VARCHAR(300),
    ADD COLUMN cover_asset_id UUID REFERENCES cms.assets(id) ON DELETE RESTRICT,
    ADD COLUMN credit_mode VARCHAR(40) NOT NULL DEFAULT 'NSS_UENF';

ALTER TABLE identity.access_requests
    ADD COLUMN requested_permissions TEXT[] NOT NULL DEFAULT '{}',
    ADD COLUMN approved_permissions TEXT[] NOT NULL DEFAULT '{}';

ALTER TABLE veterinary.notifications
    ADD COLUMN age_unknown_reason VARCHAR(80);

ALTER TABLE identity.access_requests
    ADD CONSTRAINT ck_access_requested_permissions
        CHECK (requested_permissions <@ ARRAY['map.human.view', 'map.animal.view']::TEXT[]),
    ADD CONSTRAINT ck_access_approved_permissions
        CHECK (approved_permissions <@ requested_permissions);

CREATE OR REPLACE FUNCTION identity.validate_access_request_write()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'INSERT' AND cardinality(NEW.requested_permissions) = 0 THEN
        RAISE EXCEPTION 'requested_permissions must not be empty' USING ERRCODE = '23514';
    END IF;
    IF TG_OP = 'INSERT' THEN
        IF char_length(btrim(NEW.justification)) < 20 THEN
            RAISE EXCEPTION 'justification must contain at least 20 non-padding characters' USING ERRCODE = '23514';
        END IF;
    ELSIF NEW.justification IS DISTINCT FROM OLD.justification THEN
        IF char_length(btrim(NEW.justification)) < 20 THEN
            RAISE EXCEPTION 'justification must contain at least 20 non-padding characters' USING ERRCODE = '23514';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER tr_access_request_write_validation
    BEFORE INSERT OR UPDATE ON identity.access_requests
    FOR EACH ROW EXECUTE FUNCTION identity.validate_access_request_write();

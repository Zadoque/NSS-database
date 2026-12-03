#!/bin/sh
set -eu

image=${NSS_DATABASE_IMAGE:-nss-database:baseline}
pg_image=${POSTGRES_TEST_IMAGE:-postgres:16-alpine}
name="nss-schema-smoke-$$"
tmp=$(mktemp -d)
trap 'docker rm -f -v "$name" >/dev/null 2>&1 || true; docker network rm "$name" >/dev/null 2>&1 || true; rm -rf "$tmp"' EXIT
cat > "$tmp/roles.env" <<'ENV'
POSTGRES_ADMIN_USER=smoke_admin
POSTGRES_ADMIN_PASSWORD=local-admin-password
POSTGRES_HOST=postgres
APP_RUNTIME_USER=smoke_app
APP_RUNTIME_PASSWORD=local-app-password
APP_MIGRATOR_USER=smoke_app_migrator
APP_MIGRATOR_PASSWORD=local-app-migrator-password
ANALYTICS_READER_USER=smoke_reader
ANALYTICS_READER_PASSWORD=local-reader-password
ANALYTICS_WRITER_USER=smoke_writer
ANALYTICS_WRITER_PASSWORD=local-writer-password
ANALYTICS_MIGRATOR_USER=smoke_analytics_migrator
ANALYTICS_MIGRATOR_PASSWORD=local-analytics-migrator-password
GRAFANA_DB_USER=smoke_grafana
GRAFANA_DB_PASSWORD=local-grafana-password
ENV

docker network create "$name" >/dev/null
docker run --detach --name "$name" --network "$name" --network-alias postgres \
    -e POSTGRES_USER=smoke_admin -e POSTGRES_PASSWORD=local-admin-password "$pg_image" >/dev/null
attempt=0
until docker exec "$name" pg_isready -h 127.0.0.1 -U smoke_admin -d postgres >/dev/null; do
    attempt=$((attempt+1))
    test "$attempt" -lt 30
    sleep 1
done

sql() { docker exec -i "$name" psql -X -v ON_ERROR_STOP=1 -qAt -U smoke_admin -d "$@"; }
migrate() {
    docker run --rm --network "$name" --env-file "$tmp/roles.env" \
        -e POSTGRES_DB="$1" -e POSTGRES_APP_DB="$2" "$image" "${3:-apply}"
}

migrate nss_combined nss_combined
before=$(sql nss_combined -c "SELECT string_agg(component||':'||version||':'||checksum||':'||applied_at, ',' ORDER BY component) FROM nss_schema.version")
migrate nss_combined nss_combined
after=$(sql nss_combined -c "SELECT string_agg(component||':'||version||':'||checksum||':'||applied_at, ',' ORDER BY component) FROM nss_schema.version")
test "$before" = "$after"

migrate nss_analytics nss_app provision
migrate nss_analytics nss_app migrate
test "$(sql nss_app -c "SELECT component||':'||version FROM nss_schema.version")" = 'app:003'
test "$(sql nss_analytics -c "SELECT component||':'||version FROM nss_schema.version")" = 'analytics:001'
test "$(sql nss_app -c "SELECT has_database_privilege('smoke_reader','nss_app','CONNECT') AND has_column_privilege('smoke_reader','veterinary.v_ingestion_eligible','source_record_id','SELECT') AND has_column_privilege('smoke_reader','veterinary.v_ingestion_eligible','notification_municipality_ibge','SELECT') AND NOT has_column_privilege('smoke_reader','veterinary.v_ingestion_eligible','source_event_id','SELECT') AND NOT has_column_privilege('smoke_reader','veterinary.v_ingestion_eligible','clinic_id','SELECT') AND NOT has_column_privilege('smoke_reader','veterinary.v_ingestion_eligible','validated_at','SELECT') AND NOT has_table_privilege('smoke_reader','veterinary.v_ingestion_eligible','INSERT') AND NOT EXISTS (SELECT FROM pg_attribute WHERE attrelid='veterinary.v_ingestion_eligible'::regclass AND attname IN ('municipality_ibge','neighborhood_id') AND NOT attisdropped)")" = t

test "$(sql nss_analytics -c "SELECT to_regclass('public.users') IS NULL AND NOT has_database_privilege('smoke_app', 'nss_analytics', 'CONNECT')")" = t
test "$(sql nss_app -c "SELECT to_regnamespace('analytics') IS NULL AND NOT has_database_privilege('smoke_writer', 'nss_app', 'CONNECT')")" = t

if grep -R -n -E '^[[:space:]]*ALTER[[:space:]]+TABLE' migrations/001; then
    printf 'Baseline 001 contém ALTER TABLE\n' >&2
    exit 1
fi

sql nss_combined <<'SQL'
DO $$
BEGIN
  ASSERT (SELECT count(*) FROM nss_schema.version) = 2;
  ASSERT to_regclass('public.refresh_sessions') IS NULL;
  ASSERT (SELECT count(*) FROM pg_tables WHERE schemaname = 'analytics') = 12;
  ASSERT EXISTS (SELECT FROM analytics.dim_unidade_saude WHERE cd_unidade='0000000');
  ASSERT EXISTS (SELECT FROM analytics.dim_classificacao WHERE codigo='NI');
  ASSERT EXISTS (SELECT FROM analytics.dim_evolucao WHERE codigo='NI');
  ASSERT pg_get_indexdef('analytics.idx_fato_casos_territorio_recorte'::regclass)
      LIKE '%notification_district_id, cd_sexo, batch_id)%';
  ASSERT NOT has_schema_privilege('smoke_app', 'public', 'CREATE');
  ASSERT NOT has_table_privilege('smoke_app', 'analytics.fato_casos', 'SELECT');
  ASSERT has_table_privilege('smoke_reader', 'analytics.fato_casos', 'SELECT');
  ASSERT NOT has_table_privilege('smoke_reader', 'analytics.fato_casos', 'INSERT');
  ASSERT has_table_privilege('smoke_grafana', 'analytics.pipeline_execution_metrics', 'SELECT');
  ASSERT has_table_privilege('smoke_grafana', 'analytics.pipeline_publications', 'SELECT');
  ASSERT has_table_privilege('smoke_grafana', 'analytics.pipeline_current_publication', 'SELECT');
  ASSERT has_table_privilege('smoke_reader', 'analytics.pipeline_metadata_current', 'SELECT');
  ASSERT has_table_privilege('smoke_reader', 'analytics.pipeline_metadata_history', 'SELECT');
  ASSERT has_table_privilege('smoke_grafana', 'analytics.pipeline_metadata_current', 'SELECT');
  ASSERT has_table_privilege('smoke_grafana', 'analytics.pipeline_metadata_history', 'SELECT');
  ASSERT NOT has_table_privilege('smoke_grafana', 'analytics.fato_casos', 'SELECT');
  ASSERT NOT has_table_privilege('smoke_grafana', 'analytics.pipeline_publications', 'UPDATE');
  ASSERT NOT has_schema_privilege('smoke_writer', 'analytics', 'CREATE');
  ASSERT NOT has_schema_privilege('smoke_writer', 'public', 'CREATE');
  ASSERT NOT has_database_privilege('smoke_writer', 'nss_combined', 'CREATE');
  ASSERT (SELECT tableowner FROM pg_tables WHERE schemaname='analytics' AND tablename='fato_casos')
      = 'smoke_analytics_migrator';
  ASSERT (SELECT tableowner FROM pg_tables WHERE schemaname='public' AND tablename='users')
      = 'smoke_app_migrator';
  ASSERT (SELECT count(*) FROM identity.roles) = 9;
  ASSERT (SELECT count(*) FROM pg_constraint WHERE conname IN ('fk_issue_public_revision','fk_post_draft_revision','fk_post_published_revision') AND condeferrable) = 3;
  ASSERT EXISTS (SELECT FROM information_schema.columns WHERE table_schema='public' AND table_name='users' AND column_name='authorization_version');
  ASSERT NOT EXISTS (SELECT FROM information_schema.columns WHERE table_schema='public' AND table_name='user_first_access' AND column_name='authorization_version');
  ASSERT to_regclass('veterinary.notifications') IS NOT NULL;
  ASSERT has_database_privilege('smoke_reader', 'nss_combined', 'CONNECT');
  ASSERT has_schema_privilege('smoke_reader', 'veterinary', 'USAGE');
  ASSERT has_column_privilege('smoke_reader', 'veterinary.v_ingestion_eligible', 'source_record_id', 'SELECT');
  ASSERT has_column_privilege('smoke_reader', 'veterinary.v_ingestion_eligible', 'notification_municipality_ibge', 'SELECT');
  ASSERT NOT EXISTS (SELECT FROM pg_attribute WHERE attrelid='veterinary.v_ingestion_eligible'::regclass AND attname IN ('municipality_ibge','neighborhood_id') AND NOT attisdropped);
  ASSERT NOT has_column_privilege('smoke_reader', 'veterinary.v_ingestion_eligible', 'source_event_id', 'SELECT');
  ASSERT NOT has_column_privilege('smoke_reader', 'veterinary.v_ingestion_eligible', 'clinic_id', 'SELECT');
  ASSERT NOT has_column_privilege('smoke_reader', 'veterinary.v_ingestion_eligible', 'validated_at', 'SELECT');
  ASSERT NOT has_table_privilege('smoke_reader', 'veterinary.v_ingestion_eligible', 'INSERT');
  ASSERT to_regclass('municipal.uploads') IS NOT NULL;
  ASSERT to_regclass('cms.posts') IS NOT NULL;
  ASSERT (SELECT count(*) FROM information_schema.columns WHERE table_schema='cms' AND table_name='post_revisions' AND column_name IN ('summary','subtitle','cover_asset_id','credit_mode')) = 4;
  ASSERT (SELECT is_nullable='NO' FROM information_schema.columns WHERE table_schema='cms' AND table_name='post_revisions' AND column_name='credit_mode');
  ASSERT (SELECT count(*) FROM information_schema.columns WHERE table_schema='identity' AND table_name='access_requests' AND column_name IN ('requested_permissions','approved_permissions')) = 2;
  ASSERT EXISTS (SELECT FROM pg_constraint WHERE conrelid='identity.access_requests'::regclass AND conname='ck_access_approved_permissions');
  ASSERT EXISTS (SELECT FROM pg_trigger WHERE tgrelid='identity.access_requests'::regclass AND tgname='tr_access_request_write_validation' AND NOT tgisinternal);
  ASSERT EXISTS (SELECT FROM information_schema.columns WHERE table_schema='veterinary' AND table_name='notifications' AND column_name='age_unknown_reason');
  ASSERT to_regclass('bulletins.issues') IS NOT NULL;
  ASSERT to_regclass('messaging.outbox') IS NOT NULL;
  ASSERT to_regclass('messaging.email_template_versions') IS NOT NULL;
  ASSERT to_regclass('analytics_animal.fato_clinical') IS NOT NULL;
  ASSERT to_regclass('analytics_animal.fato_esporo_historical') IS NOT NULL;
  ASSERT has_schema_privilege('smoke_reader', 'analytics_animal', 'USAGE');
  ASSERT NOT has_schema_privilege('smoke_reader', 'analytics_animal', 'CREATE');
  ASSERT has_table_privilege('smoke_reader', 'analytics_animal.fato_clinical', 'SELECT');
  ASSERT has_table_privilege('smoke_reader', 'analytics_animal.fato_esporo_historical', 'SELECT');
  ASSERT NOT has_table_privilege('smoke_reader', 'analytics_animal.fato_clinical', 'INSERT');
  ASSERT has_table_privilege('smoke_reader', 'analytics_animal.pipeline_metadata_current', 'SELECT');
  ASSERT has_table_privilege('smoke_reader', 'analytics_animal.pipeline_metadata_history', 'SELECT');
  ASSERT NOT has_table_privilege('smoke_reader', 'analytics_animal.pipeline_metadata_current', 'INSERT');
  ASSERT (SELECT count(*) FROM messaging.email_template_versions WHERE status='ACTIVE') = 10;
  ASSERT (SELECT count(*) FROM messaging.email_template_versions WHERE status='ACTIVE' AND template_key IN ('INVITATION','VERIFY_EMAIL') AND plain_text_template LIKE '%{{actionUrl}}%' AND html_template LIKE '%{{actionUrl}}%') = 2;
  ASSERT (SELECT count(*) FROM messaging.email_template_versions WHERE template_key IN ('INVITATION','VERIFY_EMAIL') AND version=1 AND status='RETIRED') = 2;
  ASSERT (SELECT count(*) FROM messaging.email_template_versions WHERE status='ACTIVE' AND template_key IN ('INVITATION','VERIFY_EMAIL') AND content_sha256 = encode(sha256(convert_to(subject_template,'UTF8') || decode('00','hex') || convert_to(plain_text_template,'UTF8') || decode('00','hex') || convert_to(html_template,'UTF8')), 'hex')) = 2;
  ASSERT has_table_privilege('smoke_app', 'messaging.email_template_versions', 'SELECT');
  ASSERT NOT has_table_privilege('smoke_app', 'messaging.email_template_versions', 'INSERT'), 'runtime can insert email templates';
  ASSERT NOT has_table_privilege('smoke_app', 'messaging.email_template_versions', 'UPDATE'), 'runtime can update email templates';
  ASSERT NOT has_table_privilege('smoke_app', 'messaging.email_template_versions', 'DELETE'), 'runtime can delete email templates';
END $$;

SET ROLE smoke_app;
INSERT INTO public.users (email) VALUES ('smoke@example.invalid');
SELECT authorization_version = 0 FROM public.users WHERE email = 'smoke@example.invalid';
INSERT INTO identity.user_roles(user_id, role_id)
SELECT u.id, r.id FROM public.users u, identity.roles r
WHERE u.email = 'smoke@example.invalid' AND r.code = 'USUARIO_COMUM';
SELECT authorization_version = 1 FROM public.users WHERE email = 'smoke@example.invalid';
INSERT INTO public.users (email) VALUES ('chief@example.invalid');
INSERT INTO identity.user_roles(user_id, role_id)
SELECT u.id, r.id FROM public.users u, identity.roles r
WHERE u.email = 'chief@example.invalid' AND r.code = 'CHEFE_GERAL';
INSERT INTO identity.access_requests
    (id, request_code, email_normalized, applicant_name, justification, desired_role, status, requested_permissions)
VALUES ('00000000-0000-0000-0000-000000000001', 'NSS-SMOKE-003', 'smoke@example.invalid',
        'Smoke User', 'Solicitação válida para verificação', 'USUARIO_COMUM',
        'AWAITING_EMAIL', ARRAY['map.human.view']);
DO $$
BEGIN
  BEGIN
    UPDATE identity.access_requests
       SET justification = 'curta'
     WHERE request_code = 'NSS-SMOKE-003';
    RAISE EXCEPTION 'migration aceitou justificativa nova curta';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;
  BEGIN
    UPDATE identity.access_requests
       SET approved_permissions = ARRAY['map.animal.view']
     WHERE request_code = 'NSS-SMOKE-003';
    RAISE EXCEPTION 'migration aceitou permissão não solicitada';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;
END $$;
RESET ROLE;
SET ROLE smoke_writer;
INSERT INTO analytics_animal.fato_esporo (data_notificacao, especie, sexo_animal, idade_animal, castrado)
VALUES (timestamp '2026-01-01', 'Felino', 'F', '2 anos', 'Sim');
INSERT INTO analytics_animal.fato_esporo_historical
    (source_dataset, notification_municipality_ibge, notification_date, ano, mes, date_status,
     species_code, species_label, sex_code, sex_label, castration_code,
     castration_label, age_band_code, age_band, raw_breed, normalized_breed,
     raw_cnes, cnes_validation_status, cases_total, batch_id)
VALUES ('ESPORO_HISTORICAL_GABRIEL', '3301009', date '2026-01-01', 2026, 1, 'AVAILABLE', 1, 'Felino',
        'F', 'Femea', 2, 'Sim', 0, 'Não informado', 'SRD', 'SRD',
        '6298109', 'VALIDATED', 1, 'smoke-historical');
INSERT INTO analytics_animal.fato_clinical
    (source_dataset, geographic_basis, disease_code, date_status, territory_basis,
     species_code, sex_code, age_band, breed, is_mixed_breed, cases_total, batch_id)
VALUES ('VET_WEB_VERIFIED', 'NOTIFICATION_MUNICIPALITY', 'ESPORO',
        'UNKNOWN_DATE', 'UNKNOWN_TERRITORY', 1, 'i', 'Não informado',
        'Não informado', false, 1, 'clinical-smoke');
INSERT INTO analytics.dim_doenca VALUES ('DENG', 'Dengue');
INSERT INTO analytics.dim_municipio VALUES ('3304557', 'Rio de Janeiro', '33', 'Rio de Janeiro');
INSERT INTO analytics.fato_casos (disease_codigo, ano, mes, cd_mun, cases_total, batch_id)
VALUES ('DENG', 2024, 1, '3304557', 1, 'teste-a'), ('DENG', 2024, 1, '3304557', 2, 'teste-b');
INSERT INTO analytics.pipeline_current_publication (disease_codigo, ano, cd_mun, batch_id, source_extracted_timestamp)
VALUES ('DENG', 2024, '3304557', 'teste-b', now());
RESET ROLE;
SET ROLE smoke_reader;
DO $$ BEGIN
  ASSERT (SELECT sum(f.cases_total) FROM analytics.fato_casos f
          JOIN analytics.pipeline_current_publication p USING (disease_codigo, ano, cd_mun, batch_id)) = 2;
END $$;
RESET ROLE;
SQL

sql nss_combined -c "REVOKE USAGE ON SCHEMA analytics_animal FROM smoke_reader"
test "$(sql nss_combined -c "SELECT has_schema_privilege('smoke_reader','analytics_animal','USAGE')")" = f
migrate nss_combined nss_combined provision
test "$(sql nss_combined -c "SELECT has_schema_privilege('smoke_reader','analytics_animal','USAGE')")" = t

if sql nss_combined -c "SET ROLE smoke_app; UPDATE identity.user_roles SET status='REVOKED', revoked_at=now() WHERE user_id=(SELECT id FROM public.users WHERE email='chief@example.invalid');" >"$tmp/last-chief.log" 2>&1; then
    printf 'Migração permitiu remover o último CHEFE_GERAL\n' >&2
    exit 1
fi
grep -q 'último CHEFE_GERAL' "$tmp/last-chief.log"

printf '\n-- checksum alterado\n' > "$tmp/modified.sql"
if docker run --rm --network "$name" --env-file "$tmp/roles.env" \
    -e POSTGRES_DB=nss_combined -v "$tmp/modified.sql:/opt/nss-database/migrations/003/editorial-identity-veterinary.sql:ro" \
    "$image" migrate > "$tmp/checksum.log" 2>&1; then
    printf 'Migração aceitou checksum divergente\n' >&2
    exit 1
fi
grep -q 'checksum da configuração' "$tmp/checksum.log"

sql postgres -c 'CREATE DATABASE nss_replaced'
sql nss_replaced -c "CREATE SCHEMA nss_schema; CREATE TABLE nss_schema.version (component text PRIMARY KEY, version text NOT NULL, checksum text NOT NULL, applied_at timestamptz NOT NULL DEFAULT now()); INSERT INTO nss_schema.version(component, version, checksum) VALUES ('app', '0010', 'old-baseline');"
if migrate nss_replaced nss_replaced migrate > "$tmp/replaced-baseline.log" 2>&1; then
    printf 'Migração aceitou versão anterior removida do baseline\n' >&2
    exit 1
fi
grep -q 'Versão instalada app/0010 não está neste baseline' "$tmp/replaced-baseline.log"

sql postgres -c 'CREATE DATABASE nss_legacy'
sql nss_legacy -c 'CREATE TABLE public.users (id integer)'
if migrate nss_legacy nss_legacy > "$tmp/legacy.log" 2>&1; then
    printf 'Migração aceitou banco legado\n' >&2
    exit 1
fi
grep -q 'Banco legado detectado' "$tmp/legacy.log"
# Um componente já registrado não deve ocultar objetos legados do outro componente.
sql nss_app -c 'CREATE SCHEMA analytics; CREATE TABLE analytics.fato_casos (id integer)'
if migrate nss_app nss_app migrate > "$tmp/mixed-legacy.log" 2>&1; then
    printf 'Migração aceitou analytics legado em banco com app registrado\n' >&2
    exit 1
fi
grep -q 'Banco legado detectado' "$tmp/mixed-legacy.log"
test "$(sql nss_app -c "SELECT count(*) FROM nss_schema.version WHERE component = 'analytics'")" = 0
printf 'Schema app 003: migrations por domínio, constraints cíclicas, grants, reexecução, trigger de autorização e checksum conferidos.\n'
test "$(sql nss_analytics -c "SELECT count(*) FROM analytics_animal.fato_clinical")" = 0
printf 'Migration analytics 001: Gold histórica ESPORO, metadata de qualidade e permissões conferidas.\n'
test "$(sql nss_app -c "SELECT count(*) FROM messaging.outbox WHERE payload ? 'token'")" = 0
test "$(sql nss_app -c "SELECT count(*) FROM messaging.outbox WHERE status='SENT' AND payload ? 'tokenCiphertext'")" = 0
printf 'Baseline app: tokens em claro ausentes, links dos templates e grants de runtime conferidos.\n'

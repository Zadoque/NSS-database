#!/bin/sh
set -eu

root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
: "${POSTGRES_ADMIN_USER:?Informe POSTGRES_ADMIN_USER}"
: "${POSTGRES_ADMIN_PASSWORD:?Informe POSTGRES_ADMIN_PASSWORD}"
: "${POSTGRES_DB:?Informe POSTGRES_DB}"
POSTGRES_APP_DB=${POSTGRES_APP_DB:-$POSTGRES_DB}
components=${NSS_DATABASE_COMPONENTS:-all}
export PGHOST=${POSTGRES_HOST:-db} PGPORT=${POSTGRES_PORT:-5432}
export PGUSER=$POSTGRES_ADMIN_USER PGPASSWORD=$POSTGRES_ADMIN_PASSWORD PGCONNECT_TIMEOUT=5

name() {
    case "$1" in
        ''|[0-9]*|*[!a-z0-9_]*) printf 'Identificador PostgreSQL inválido: %s\n' "$1" >&2; exit 2 ;;
    esac
    if [ "${#1}" -gt 63 ]; then
        printf 'Identificador PostgreSQL muito longo: %s\n' "$1" >&2
        exit 2
    fi
}

psql_db() {
    database=$1
    shift
    psql --no-psqlrc --set ON_ERROR_STOP=1 --dbname "$database" "$@"
}

validate_roles() {
    seen=" $POSTGRES_ADMIN_USER "
    for role in "$@"; do
        name "$role"
        case "$seen" in
            *" $role "*) printf 'Cada papel precisa ter uma identidade distinta: %s\n' "$role" >&2; exit 2 ;;
        esac
        seen="$seen$role "
    done
}

ensure_database() {
    psql_db postgres --set target_db="$1" <<'SQL'
SELECT format('CREATE DATABASE %I', :'target_db')
WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = :'target_db') \gexec
SQL
}

component_files() {
    version=$1
    component=$2
    directory="$root/migrations/$version"
    [ -d "$directory" ] || return 0
    if [ "$component" = analytics ]; then
        [ ! -f "$directory/analytics.sql" ] || printf '%s\n' "migrations/$version/analytics.sql"
        return
    fi
    [ ! -f "$directory/user.sql" ] || printf '%s\n' "migrations/$version/user.sql"
    find "$directory" -maxdepth 1 -type f -name '*.sql' \
        ! -name analytics.sql ! -name user.sql -print |
        LC_ALL=C sort | sed "s#^$root/##"
}

checksum_for() {
    component_files "$1" "$2" |
        (cd "$root" && while IFS= read -r file; do sha256sum "$file"; done) |
        sha256sum | cut -d ' ' -f 1
}

check_new_database() {
    psql_db "$1" --set component="$2" <<'SQL'
SELECT to_regclass('nss_schema.version') IS NOT NULL AS history \gset
\if :history
SELECT EXISTS (SELECT FROM nss_schema.version WHERE component = :'component') AS registered \gset
\else
\set registered false
\endif
\if :registered
\else
SELECT CASE :'component'
    WHEN 'app' THEN to_regclass('public.users') IS NOT NULL
                  OR to_regclass('public.user_first_access') IS NOT NULL
                  OR to_regclass('public.flyway_schema_history') IS NOT NULL
    ELSE to_regnamespace('analytics') IS NOT NULL
         OR to_regnamespace('analytics_animal') IS NOT NULL
         OR to_regclass('public.alembic_version') IS NOT NULL
END AS legacy \gset
\if :legacy
DO $$ BEGIN RAISE EXCEPTION 'Banco legado detectado. Prepare um banco vazio ou ensaie a transferência em uma cópia.'; END $$;
\endif
\endif
SQL
}

role() {
    psql_db postgres --set role_name="$1" --set password_variable="$2" -f "$root/scripts/role.sql"
}

provision() {
    : "${ANALYTICS_READER_PASSWORD:?Informe ANALYTICS_READER_PASSWORD}"
    : "${ANALYTICS_WRITER_PASSWORD:?Informe ANALYTICS_WRITER_PASSWORD}"
    : "${ANALYTICS_MIGRATOR_PASSWORD:?Informe ANALYTICS_MIGRATOR_PASSWORD}"
    : "${GRAFANA_DB_PASSWORD:?Informe GRAFANA_DB_PASSWORD}"
    if [ "$components" = all ]; then
        : "${APP_RUNTIME_PASSWORD:?Informe APP_RUNTIME_PASSWORD}"
        : "${APP_MIGRATOR_PASSWORD:?Informe APP_MIGRATOR_PASSWORD}"
    fi
    ensure_database "$POSTGRES_DB"
    if [ "$components" = all ] && [ "$POSTGRES_APP_DB" != "$POSTGRES_DB" ]; then
        ensure_database "$POSTGRES_APP_DB"
    fi
    if [ "$components" = all ]; then check_new_database "$POSTGRES_APP_DB" app; fi
    check_new_database "$POSTGRES_DB" analytics
    if [ "$components" = all ]; then
        role "$APP_RUNTIME_USER" APP_RUNTIME_PASSWORD
        role "$APP_MIGRATOR_USER" APP_MIGRATOR_PASSWORD
    fi
    role "$ANALYTICS_READER_USER" ANALYTICS_READER_PASSWORD
    role "$ANALYTICS_WRITER_USER" ANALYTICS_WRITER_PASSWORD
    role "$ANALYTICS_MIGRATOR_USER" ANALYTICS_MIGRATOR_PASSWORD
    role "$GRAFANA_DB_USER" GRAFANA_DB_PASSWORD
    if [ "$components" = all ]; then
        reconcile_permissions "$POSTGRES_APP_DB" app "$APP_MIGRATOR_USER"
    fi
    reconcile_permissions "$POSTGRES_DB" analytics "$ANALYTICS_MIGRATOR_USER"
}

apply_component() {
    target=$1
    component=$2
    version=$3
    migrator=$4
    files=$(component_files "$version" "$component")
    if [ -z "$files" ]; then
        printf 'Migration %s/%s não existe no artefato instalado. Recrie um banco vazio para aplicar o baseline.\n' "$version" "$component" >&2
        return 1
    fi
    checksum=$(checksum_for "$version" "$component")
    migration=$(mktemp)
    printf '%s\n' "$files" | while IFS= read -r file; do
        printf '\\i %s\n' "$root/$file"
    done > "$migration"
    if psql_db "$target" --single-transaction \
        --set component="$component" --set target_db="$target" \
        --set version="$version" --set checksum="$checksum" --set migration_file="$migration" \
        --set migrator="$migrator" --set app_runtime="${APP_RUNTIME_USER:-unused}" \
        --set analytics_reader="$ANALYTICS_READER_USER" --set analytics_writer="$ANALYTICS_WRITER_USER" \
        --set grafana="$GRAFANA_DB_USER" -f "$root/scripts/apply.sql"; then
        rm -f "$migration"
    else
        status=$?
        rm -f "$migration"
        return "$status"
    fi
}

reconcile_permissions() {
    target=$1
    component=$2
    migrator=$3
    current=$(psql_db "$target" -Atqc "SELECT version FROM nss_schema.version WHERE component = '$component'" 2>/dev/null || true)
    [ -n "$current" ] || return 0
    apply_component "$target" "$component" "$current" "$migrator"
}

migrate_component() {
    target=$1
    component=$2
    migrator=$3
    current=$(psql_db "$target" -Atqc "
        SELECT COALESCE((SELECT version FROM nss_schema.version
                         WHERE component = '$component'), '0000')
    " 2>/dev/null || printf '0000')
    if [ "$current" != 0000 ]; then
        if [ -z "$(component_files "$current" "$component")" ]; then
            printf 'Versão instalada %s/%s não está neste baseline. Recrie um banco vazio antes de aplicar migrations.\n' "$component" "$current" >&2
            exit 1
        fi
        # Validate the installed artifact without replaying an old migration.
        # Older migrations may be intentionally non-idempotent; only newer
        # versions are applied below.
        expected_checksum=$(checksum_for "$current" "$component")
        installed_checksum=$(psql_db "$target" -Atqc "
            SELECT checksum FROM nss_schema.version WHERE component = '$component'
        ")
        if [ "$installed_checksum" != "$expected_checksum" ]; then
            printf 'Falha de checksum da configuração: migration %s/%s diverge do artefato instalado.\n' "$current" "$component" >&2
            exit 1
        fi
    fi
    for migration_dir in "$root"/migrations/*; do
        [ -d "$migration_dir" ] || continue
        version=${migration_dir##*/}
        if [ -n "$(component_files "$version" "$component")" ]; then
            if [ "$version" -gt "$current" ]; then
                apply_component "$target" "$component" "$version" "$migrator"
            fi
        fi
    done
}

migrate() {
    if [ "$components" = all ]; then check_new_database "$POSTGRES_APP_DB" app; fi
    check_new_database "$POSTGRES_DB" analytics
    if [ "$components" = all ]; then
        migrate_component "$POSTGRES_APP_DB" app "$APP_MIGRATOR_USER"
    fi
    migrate_component "$POSTGRES_DB" analytics "$ANALYTICS_MIGRATOR_USER"
}

name "$POSTGRES_DB"
name "$POSTGRES_APP_DB"
: "${ANALYTICS_READER_USER:?Informe ANALYTICS_READER_USER}"
: "${ANALYTICS_WRITER_USER:?Informe ANALYTICS_WRITER_USER}"
: "${ANALYTICS_MIGRATOR_USER:?Informe ANALYTICS_MIGRATOR_USER}"
: "${GRAFANA_DB_USER:?Informe GRAFANA_DB_USER}"

case "$components" in
    all)
        : "${APP_RUNTIME_USER:?Informe APP_RUNTIME_USER}"
        : "${APP_MIGRATOR_USER:?Informe APP_MIGRATOR_USER}"
        validate_roles "$APP_RUNTIME_USER" "$APP_MIGRATOR_USER" \
            "$ANALYTICS_READER_USER" "$ANALYTICS_WRITER_USER" "$ANALYTICS_MIGRATOR_USER" "$GRAFANA_DB_USER"
        ;;
    analytics) validate_roles "$ANALYTICS_READER_USER" "$ANALYTICS_WRITER_USER" "$ANALYTICS_MIGRATOR_USER" "$GRAFANA_DB_USER" ;;
    *) printf 'Componente NSS inválido: %s\n' "$components" >&2; exit 2 ;;
esac

case "${1:-apply}" in
    provision) provision ;;
    migrate) migrate ;;
    apply) provision; migrate ;;
    *) printf 'Uso: database.sh [apply|provision|migrate]\n' >&2; exit 2 ;;
esac

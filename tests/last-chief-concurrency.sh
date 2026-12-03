#!/usr/bin/env bash
set -u

image=${NSS_DATABASE_IMAGE:-nss-database:baseline}
name="nss-last-chief-concurrency-$$"
tmp=$(mktemp -d)
cleanup() {
  docker rm -f -v "$name" >/dev/null 2>&1 || true
  docker network rm "$name" >/dev/null 2>&1 || true
  rm -rf "$tmp"
}
trap cleanup EXIT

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
docker run -d --name "$name" --network "$name" --network-alias postgres \
  -e POSTGRES_USER=smoke_admin -e POSTGRES_PASSWORD=local-admin-password postgres:16-alpine >/dev/null
for _ in $(seq 1 40); do
  docker exec "$name" pg_isready -h 127.0.0.1 -U smoke_admin -d postgres >/dev/null 2>&1 && break
  sleep 1
done
docker exec "$name" psql -X -v ON_ERROR_STOP=1 -U smoke_admin -d postgres -c 'CREATE DATABASE nss_combined' >/dev/null
docker run --rm --network "$name" --env-file "$tmp/roles.env" \
  -e POSTGRES_DB=nss_combined -e POSTGRES_APP_DB=nss_combined "$image" apply >/dev/null

sql() { docker exec "$name" psql -X -v ON_ERROR_STOP=1 -qAt -U smoke_admin -d nss_combined -c "$1"; }
sql "INSERT INTO public.users(email) VALUES ('chief-a@nss.test'),('chief-b@nss.test');
      INSERT INTO identity.user_roles(user_id, role_id)
      SELECT u.id, r.id FROM public.users u CROSS JOIN identity.roles r
      WHERE u.email IN ('chief-a@nss.test','chief-b@nss.test') AND r.code='CHEFE_GERAL';"

revoke_one() {
  local email=$1
  docker exec "$name" psql -X -v ON_ERROR_STOP=1 -qAt -U smoke_admin -d nss_combined -c \
    "BEGIN; SELECT pg_sleep(0.5); UPDATE identity.user_roles SET status='REVOKED', revoked_at=now() WHERE user_id=(SELECT id FROM public.users WHERE email='$email') AND status='ACTIVE'; COMMIT;"
}

revoke_one chief-a@nss.test >"$tmp/a.log" 2>&1 & pid_a=$!
revoke_one chief-b@nss.test >"$tmp/b.log" 2>&1 & pid_b=$!
set +e
wait "$pid_a"; result_a=$?
wait "$pid_b"; result_b=$?
set -e

active=$(sql "SELECT count(*) FROM identity.user_roles ur JOIN identity.roles r ON r.id=ur.role_id WHERE r.code='CHEFE_GERAL' AND ur.status='ACTIVE';")
if [[ "$active" != 1 || $((result_a + result_b)) -eq 0 || $((result_a + result_b)) -eq 2 ]]; then
  cat "$tmp/a.log" "$tmp/b.log" >&2
  echo "concorrência inesperada: result_a=$result_a result_b=$result_b active=$active" >&2
  exit 1
fi
echo "concurrency=ok one_commit_one_rejection active_chiefs=$active"

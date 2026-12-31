#!/usr/bin/env bash
# A throwaway copy of the backend's database: Postgres with every migration, and PostgREST in front of it (as on Supabase).
#   PGBIN=/usr/lib/postgresql/16/bin POSTGREST=/opt/pgrst/postgrest tests/local-db.sh start|stop
# Prints the two variables the Next.js server needs.
set -euo pipefail
cd "$(dirname "$0")/../.."
DIR=${DB_DIR:-/tmp/osl-db}; PGBIN=${PGBIN:-/usr/lib/postgresql/16/bin}; POSTGREST=${POSTGREST:-postgrest}; PORT=54399; API=54398
SECRET=local-test-only-secret-that-is-32-characters-long
run() { if [ "$(id -u)" = 0 ]; then su postgres -s /bin/bash -c "$1"; else bash -c "$1"; fi; }
if [ "${1:-start}" = stop ]; then [ -f "$DIR.pgrst.pid" ] && kill "$(cat "$DIR.pgrst.pid")" || true; run "$PGBIN/pg_ctl -D $DIR -m immediate stop" >/dev/null 2>&1 || true; rm -rf "$DIR" "$DIR".*; exit; fi
mkdir -p "$DIR"; [ "$(id -u)" = 0 ] && chown postgres "$DIR"
run "$PGBIN/initdb -D $DIR -U postgres -A trust >/dev/null && $PGBIN/pg_ctl -D $DIR -o '-p $PORT -k $DIR' -l $DIR/log -w start >/dev/null"
PSQL="psql -h localhost -p $PORT -U postgres -v ON_ERROR_STOP=1 -q"
$PSQL -c "create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
  alter default privileges in schema public grant all on tables to anon, authenticated, service_role; -- Supabase's defaults at the time of 001
  grant usage on schema public to anon, authenticated, service_role;"
for f in supabase/00*.sql; do [[ "$f" == *007* && "${SKIP_LOCK:-}" ]] || $PSQL -f "$f"; done
printf 'db-uri = "postgres://postgres@localhost:%s/postgres"\ndb-schemas = "public"\ndb-anon-role = "anon"\njwt-secret = "%s"\nserver-port = %s\n' $PORT "$SECRET" $API > "$DIR.pgrst.conf"
"$POSTGREST" "$DIR.pgrst.conf" >"$DIR.pgrst.log" 2>&1 & echo $! > "$DIR.pgrst.pid"
for _ in $(seq 50); do curl -s "localhost:$API/" >/dev/null && break; sleep 0.1; done
KEY=$(node -e 'const c=require("crypto"),b=(x)=>Buffer.from(x).toString("base64url"),h=b(`{"alg":"HS256","typ":"JWT"}`)+"."+b(`{"role":"service_role"}`);console.log(h+"."+c.createHmac("sha256",process.argv[1]).update(h).digest("base64url"))' "$SECRET")
echo "SUPABASE_REST_URL=http://localhost:$API"; echo "SUPABASE_SECRET_KEY=$KEY"

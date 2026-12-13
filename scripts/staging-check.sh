#!/usr/bin/env bash
set -euo pipefail
umask 077
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SERVER="$ROOT/server"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/alaber-staging.XXXXXX")"
ENV_FILE="$WORK/staging.env"
DB="$WORK/staging.sqlite"
RESTORED_DB="$WORK/restored.sqlite"
BACKUP_DIR="$WORK/backups"
RECOVERY_DIR="$WORK/recovery"
KEY_FILE="$WORK/staging-backup.secret"
LOG="$WORK/server.log"
PID=''
API_PORT="${STAGING_API_PORT:-3310}"
API_URL="http://127.0.0.1:$API_PORT/v1"
cleanup() {
  if [[ -n "$PID" ]] && kill -0 "$PID" 2>/dev/null; then
    kill -TERM "$PID" 2>/dev/null || true
    for _ in $(seq 1 20); do kill -0 "$PID" 2>/dev/null || break; sleep 0.2; done
    kill -KILL "$PID" 2>/dev/null || true
  fi
  rm -rf "$WORK"
}
trap cleanup EXIT
mkdir -p "$BACKUP_DIR" "$RECOVERY_DIR"
chmod 700 "$WORK" "$BACKUP_DIR" "$RECOVERY_DIR"
openssl rand -hex 32 > "$KEY_FILE"
chmod 600 "$KEY_FILE"
cat > "$ENV_FILE" <<EOF
NODE_ENV=staging
PORT=$API_PORT
SQLITE_DATABASE_PATH=$DB
AUTH_JWT_SECRET=$(openssl rand -hex 32)
CORS_ORIGINS=http://127.0.0.1:5173
EXTERNAL_CONNECTOR_ENABLED=false
EXTERNAL_CONNECTOR_ALLOWED_HOSTS=
ALABER_CONNECT_ENABLED=false
WHATSAPP_ENABLED=false
EOF
chmod 600 "$ENV_FILE"
(
  cd "$SERVER"
  npm run build >/dev/null
  set -a
  source "$ENV_FILE"
  set +a
  nohup node dist/main.js > "$LOG" 2>&1 < /dev/null &
  echo "$!" > "$WORK/server.pid"
)
PID="$(cat "$WORK/server.pid")"
ready=false
for _ in $(seq 1 40); do
  if curl -fsS --connect-timeout 1 --max-time 2 "$API_URL/health" > "$WORK/health.json"; then ready=true; break; fi
  sleep 0.5
done
if [[ "$ready" != true ]]; then
  echo 'Staging API did not become healthy.' >&2
  tail -80 "$LOG" >&2 || true
  exit 1
fi
curl -fsS "$API_URL/catalog/companies" > "$WORK/companies.json"
curl -fsS "$API_URL/catalog/brands" > "$WORK/brands.json"
STAGING_API_URL="$API_URL" STAGING_DB="$DB" node "$ROOT/scripts/staging-sync-check.mjs" > "$WORK/sync.json"
kill -TERM "$PID"
for _ in $(seq 1 20); do kill -0 "$PID" 2>/dev/null || break; sleep 0.2; done
kill -0 "$PID" 2>/dev/null && { echo 'Staging API did not stop cleanly.' >&2; exit 1; }
PID=''
(
  cd "$SERVER"
  SQLITE_DATABASE_PATH="$DB" BACKUP_OUTPUT_DIR="$BACKUP_DIR" \
    BACKUP_ENCRYPTION_KEY_FILE="$KEY_FILE" BACKUP_RETENTION_DAYS=7 \
    npm run db:backup:retain > "$WORK/backup.json"
)
BACKUP="$(find "$BACKUP_DIR" -maxdepth 1 -type f -name '*.sqlite.enc' -print -quit)"
[[ -n "$BACKUP" && -f "$BACKUP" ]] || { echo 'Encrypted staging backup was not created.' >&2; exit 1; }
(
  cd "$SERVER"
  npm run db:restore -- "$BACKUP" "$RESTORED_DB" "$KEY_FILE" > "$WORK/restore.json"
)
[[ -f "$RESTORED_DB" ]] || { echo 'Restored staging database was not created.' >&2; exit 1; }
RESTORE_PORT=$((API_PORT + 1))
(
  cd "$SERVER"
  PORT="$RESTORE_PORT" SQLITE_DATABASE_PATH="$RESTORED_DB" \
    AUTH_JWT_SECRET="$(openssl rand -hex 32)" \
    CORS_ORIGINS="http://127.0.0.1:5173" EXTERNAL_CONNECTOR_ENABLED=false \
    ALABER_CONNECT_ENABLED=false WHATSAPP_ENABLED=false \
    nohup node dist/main.js > "$WORK/restored-server.log" 2>&1 < /dev/null &
  echo "$!" > "$WORK/restored.pid"
)
RESTORED_PID="$(cat "$WORK/restored.pid")"
cleanup_restored() {
  if kill -0 "$RESTORED_PID" 2>/dev/null; then kill -TERM "$RESTORED_PID" 2>/dev/null || true; fi
}
trap 'cleanup_restored; cleanup' EXIT
RESTORED_URL="http://127.0.0.1:$RESTORE_PORT/v1"
restored_ready=false
for _ in $(seq 1 40); do
  if curl -fsS --connect-timeout 1 --max-time 2 "$RESTORED_URL/health" > "$WORK/restored-health.json"; then restored_ready=true; break; fi
  sleep 0.5
done
if [[ "$restored_ready" != true ]]; then
  echo 'Restored staging API did not become healthy.' >&2
  tail -80 "$WORK/restored-server.log" >&2 || true
  exit 1
fi
curl -fsS "$RESTORED_URL/catalog/companies" > "$WORK/restored-companies.json"
echo "Staging simulation passed: health, catalog smoke, encrypted backup, restore, restored health."
echo "Artifacts were isolated under $WORK and removed on exit; no staging data or secrets were written to the repository."

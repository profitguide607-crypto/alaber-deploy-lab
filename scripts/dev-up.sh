#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
API_ONLY=false
if [[ $# -gt 1 ]]; then echo "Usage: $0 [--api-only]" >&2; exit 2; fi
if [[ $# -eq 1 ]]; then
  [[ "$1" == '--api-only' ]] || { echo "Usage: $0 [--api-only]" >&2; exit 2; }
  API_ONLY=true
fi
source "$ROOT/scripts/dev-process.sh"
ENV_FILE="$ROOT/.local/dev.env"
if [[ ! -f "$ENV_FILE" ]]; then echo 'Run scripts/dev-bootstrap.sh first.' >&2; exit 1; fi
set -a
# shellcheck disable=SC1090
source "$ENV_FILE"
set +a
mkdir -p "$ROOT/.local"
exec 9>"$ROOT/.local/dev.lock"
flock -n 9 || { echo 'Another dev-up/dev-down operation is in progress.' >&2; exit 1; }
API_PORT="${DEV_API_PORT:-${PORT:-3000}}"
WEB_PORT="${DEV_WEB_PORT:-5173}"
API_URL="http://127.0.0.1:$API_PORT/v1"
NODE_BIN="${NODE_BIN:-$(command -v node || true)}"
if [[ "$NODE_BIN" != /* ]]; then NODE_BIN="$(command -v "$NODE_BIN" || true)"; fi
if [[ -z "$NODE_BIN" || ! -x "$NODE_BIN" ]]; then echo 'Node.js unavailable.' >&2; exit 1; fi
NODE_BIN="$(readlink -f "$NODE_BIN")"
FLUTTER_BIN=''
if ! $API_ONLY; then
  FLUTTER_BIN="${FLUTTER_BIN:-$(command -v flutter || true)}"
  if [[ -z "$FLUTTER_BIN" && -x /home/ubuntu/tools/flutter/bin/flutter ]]; then
    FLUTTER_BIN=/home/ubuntu/tools/flutter/bin/flutter
  fi
  if [[ "$FLUTTER_BIN" != /* ]]; then FLUTTER_BIN="$(command -v "$FLUTTER_BIN" || true)"; fi
  if [[ -z "$FLUTTER_BIN" || ! -x "$FLUTTER_BIN" ]]; then echo 'Flutter SDK unavailable; use --api-only.' >&2; exit 1; fi
  FLUTTER_BIN="$(readlink -f "$FLUTTER_BIN")"
fi
PORT="$API_PORT"
export NODE_BIN FLUTTER_BIN API_PORT WEB_PORT PORT
started_api_pid=''
started_api_start=''
started_web_pid=''
started_web_start=''
cleanup_on_failure() {
  local status=$?
  if (( status != 0 )); then
    if [[ -n "$started_web_pid" && -n "$started_web_start" ]] && dev_process_stop web "$started_web_pid" "$started_web_start"; then
      if ! dev_wait_for_port_clear "$WEB_PORT"; then
        echo "Web listener remains after the shutdown grace period; leaving it untouched for manual inspection." >&2
      else
        if [[ -e "$ROOT/.local/web.pid" || -L "$ROOT/.local/web.pid" ]] &&
            ! dev_remove_pidfile "$ROOT/.local/web.pid" "$started_web_pid" "$started_web_start"; then
          echo 'Web PID file changed during cleanup; leaving it for inspection.' >&2
        fi
      fi
    else
      [[ -z "$started_web_pid" ]] || echo 'Web cleanup could not prove ownership; preserving its PID file.' >&2
    fi
    if [[ -n "$started_api_pid" && -n "$started_api_start" ]] && dev_process_stop api "$started_api_pid" "$started_api_start"; then
      if ! dev_wait_for_port_clear "$API_PORT"; then
        echo "API listener remains after the shutdown grace period; leaving it untouched for manual inspection." >&2
      else
        if [[ -e "$ROOT/.local/api.pid" || -L "$ROOT/.local/api.pid" ]] &&
            ! dev_remove_pidfile "$ROOT/.local/api.pid" "$started_api_pid" "$started_api_start"; then
          echo 'API PID file changed during cleanup; leaving it for inspection.' >&2
        fi
      fi
    else
      [[ -z "$started_api_pid" ]] || echo 'API cleanup could not prove ownership; preserving its PID file.' >&2
    fi
  fi
  return "$status"
}
trap cleanup_on_failure EXIT

api_pid_file="$ROOT/.local/api.pid"
api_owned=false
if [[ -f "$api_pid_file" ]]; then
  if dev_read_pidfile "$api_pid_file"; then
    if dev_process_matches api "$DEV_PID" "$DEV_START"; then
      api_owned=true
    elif dev_process_alive "$DEV_PID"; then
      echo "API PID file refers to a live process that cannot be verified; refusing to start or stop it." >&2
      exit 1
    else
      if ! dev_wait_for_port_clear "$API_PORT"; then
        echo "Stale API PID file remains because port $API_PORT is not verified clear." >&2
        exit 1
      fi
      dev_remove_pidfile "$api_pid_file" "$DEV_PID" "$DEV_START" || {
        echo 'Stale API PID file changed during cleanup; refusing to remove it.' >&2
        exit 1
      }
    fi
  else
    echo 'API PID file is malformed; inspect and remove it manually before retrying.' >&2
    exit 1
  fi
fi
if curl -fsS --connect-timeout 2 --max-time 3 "$API_URL/health" >/dev/null 2>&1; then
  if [[ "$api_owned" != true ]]; then
    echo "API port $API_PORT responds without a verified project-owned PID; refusing to adopt it." >&2
    exit 1
  fi
  echo "API already running (verified PID $DEV_PID)."
else
  if [[ "$api_owned" == true ]]; then
    echo 'Owned API process exists but health check failed; refusing to start a duplicate. Inspect .local/api.log.' >&2
    exit 1
  fi
  (
    cd "$ROOT/server"
    npm run build
  )
  started_api_pid="$(cd "$ROOT/server" && (nohup "$NODE_BIN" "$ROOT/server/dist/main.js" > "$ROOT/.local/api.log" 2>&1 9>&- & echo $!))"
  started_api_start="$(dev_process_start_time "$started_api_pid" 2>/dev/null || true)"
  dev_write_pidfile api "$started_api_pid"
  dev_read_pidfile "$api_pid_file"
  started_api_start="$DEV_START"
  api_ready=false
  for _ in $(seq 1 40); do
    if curl -fsS --connect-timeout 2 --max-time 3 "$API_URL/health" >/dev/null 2>&1; then api_ready=true; break; fi
    sleep 1
  done
  if [[ "$api_ready" != true ]]; then
    echo 'API failed to become healthy; recent log:' >&2
    tail -60 "$ROOT/.local/api.log" >&2 || true
    exit 1
  fi
fi
for path in /catalog/companies '/catalog/products?limit=1' /catalog/brands; do
  if ! curl -fsS --connect-timeout 2 --max-time 5 "$API_URL$path" >/dev/null 2>&1; then
    echo "API route smoke check failed: $path; inspect .local/api.log." >&2
    exit 1
  fi
done
if ! dev_process_owns_listener "$DEV_PID" "$API_PORT"; then
  echo "API health/routes respond, but PID $DEV_PID does not own the listener on port $API_PORT." >&2
  exit 1
fi
if $API_ONLY; then
  printf 'API: %s/health\nLogs: %s/.local/api.log\n' "$API_URL" "$ROOT"
  exit 0
fi

web_pid_file="$ROOT/.local/web.pid"
web_owned=false
if [[ -f "$web_pid_file" ]]; then
  if dev_read_pidfile "$web_pid_file"; then
    if dev_process_matches web "$DEV_PID" "$DEV_START"; then
      web_owned=true
    elif dev_process_alive "$DEV_PID"; then
      echo "Web PID file refers to a live process that cannot be verified; refusing to start or stop it." >&2
      exit 1
    else
      if ! dev_wait_for_port_clear "$WEB_PORT"; then
        echo "Stale Web PID file remains because port $WEB_PORT is not verified clear." >&2
        exit 1
      fi
      dev_remove_pidfile "$web_pid_file" "$DEV_PID" "$DEV_START" || {
        echo 'Stale Web PID file changed during cleanup; refusing to remove it.' >&2
        exit 1
      }
    fi
  else
    echo 'Web PID file is malformed; inspect and remove it manually before retrying.' >&2
    exit 1
  fi
fi
if curl -fsS --connect-timeout 2 --max-time 3 "http://127.0.0.1:$WEB_PORT/" >/dev/null 2>&1; then
  if [[ "$web_owned" != true ]]; then
    echo "Web port $WEB_PORT responds without a verified project-owned PID; refusing to adopt it." >&2
    exit 1
  fi
  echo "Flutter Web already running (verified PID $DEV_PID)."
else
  if [[ "$web_owned" == true ]]; then
    echo 'Owned Web process exists but HTTP check failed; refusing to start a duplicate. Inspect .local/web.log.' >&2
    exit 1
  fi
  started_web_pid="$(cd "$ROOT/app" && (nohup "$FLUTTER_BIN" run -d web-server --web-hostname 127.0.0.1 \
    --web-port "$WEB_PORT" --dart-define="API_BASE_URL=$API_URL" > "$ROOT/.local/web.log" 2>&1 9>&- & echo $!))"
  started_web_start="$(dev_process_start_time "$started_web_pid" 2>/dev/null || true)"
  dev_write_pidfile web "$started_web_pid"
  dev_read_pidfile "$web_pid_file"
  started_web_start="$DEV_START"
  web_ready=false
  for _ in $(seq 1 40); do
    if curl -fsS --connect-timeout 2 --max-time 3 "http://127.0.0.1:$WEB_PORT/" >/dev/null 2>&1; then web_ready=true; break; fi
    sleep 1
  done
fi
if [[ "${web_ready:-true}" != true ]]; then
  echo 'Flutter Web failed to become ready; recent log:' >&2
  tail -60 "$ROOT/.local/web.log" >&2 || true
  exit 1
fi
if ! dev_process_owns_listener "$DEV_PID" "$WEB_PORT"; then
  echo "Web responds, but PID $DEV_PID does not own the listener on port $WEB_PORT." >&2
  exit 1
fi
printf 'API:  %s/health\nWeb:  http://127.0.0.1:%s\nLogs: %s/.local/{api,web}.log\n' "$API_URL" "$WEB_PORT" "$ROOT"

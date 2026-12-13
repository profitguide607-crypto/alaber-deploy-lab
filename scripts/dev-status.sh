#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_FILE="$ROOT/.local/dev.env"
if [[ ! -f "$ENV_FILE" ]]; then echo 'Local environment not bootstrapped.'; exit 1; fi
set -a
# shellcheck disable=SC1090
source "$ENV_FILE"
set +a
NODE_BIN="${NODE_BIN:-$(command -v node || true)}"
if [[ "$NODE_BIN" != /* ]]; then NODE_BIN="$(command -v "$NODE_BIN" || true)"; fi
[[ -z "$NODE_BIN" ]] || NODE_BIN="$(readlink -f "$NODE_BIN")"
FLUTTER_BIN="${FLUTTER_BIN:-$(command -v flutter || true)}"
if [[ -z "$FLUTTER_BIN" && -x /home/ubuntu/tools/flutter/bin/flutter ]]; then FLUTTER_BIN=/home/ubuntu/tools/flutter/bin/flutter; fi
if [[ "$FLUTTER_BIN" != /* ]]; then FLUTTER_BIN="$(command -v "$FLUTTER_BIN" || true)"; fi
[[ -z "$FLUTTER_BIN" ]] || FLUTTER_BIN="$(readlink -f "$FLUTTER_BIN")"
export NODE_BIN FLUTTER_BIN
source "$ROOT/scripts/dev-process.sh"
API_PORT="${DEV_API_PORT:-${PORT:-3000}}"
WEB_PORT="${DEV_WEB_PORT:-5173}"
export API_PORT WEB_PORT
for name in api web; do
  file="$ROOT/.local/$name.pid"
  port="$API_PORT"
  [[ "$name" != web ]] || port="$WEB_PORT"
  if [[ ! -f "$file" ]]; then
    printf '%s process: no PID file\n' "$name"
    continue
  fi
  if ! dev_read_pidfile "$file"; then
    printf '%s process: malformed PID file (preserved for inspection)\n' "$name"
  elif dev_process_matches "$name" "$DEV_PID" "$DEV_START"; then
    if dev_process_owns_listener "$DEV_PID" "$port"; then
      printf '%s process: running and owns listener (PID %s, port %s)\n' "$name" "$DEV_PID" "$port"
    else
      printf '%s process: verified PID %s does not own listener on port %s\n' "$name" "$DEV_PID" "$port"
    fi
  elif dev_process_alive "$DEV_PID"; then
    printf '%s process: PID %s is live but not verified as project-owned\n' "$name" "$DEV_PID"
  else
    printf '%s process: stopped (stale PID file)\n' "$name"
  fi
done
if curl -fsS --connect-timeout 2 --max-time 3 "http://127.0.0.1:$API_PORT/v1/health" >/dev/null 2>&1; then
  if dev_port_has_listener "$API_PORT"; then echo 'API health: healthy; listener present'; else echo 'API health: response without a verifiable listener'; fi
else
  echo 'API health: unavailable'
fi
if code="$(curl -sS --connect-timeout 2 --max-time 3 -o /dev/null -w '%{http_code}' "http://127.0.0.1:$WEB_PORT/" 2>/dev/null)" && [[ "$code" =~ ^2 ]]; then
  if dev_port_has_listener "$WEB_PORT"; then printf 'Web health: HTTP %s; listener present\n' "$code"; else printf 'Web health: HTTP %s; listener not verified\n' "$code"; fi
else
  echo 'Web health: unavailable'
fi
printf 'Web URL: http://127.0.0.1:%s\n' "$WEB_PORT"

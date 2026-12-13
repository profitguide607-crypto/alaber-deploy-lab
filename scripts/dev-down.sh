#!/usr/bin/env bash
set -euo pipefail
umask 077
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[[ -d "$ROOT/.local" ]] || { echo 'Local development directory is absent; nothing to stop.'; exit 0; }
if [[ -f "$ROOT/.local/dev.env" ]]; then
  set -a
  # shellcheck disable=SC1091
  source "$ROOT/.local/dev.env"
  set +a
fi
NODE_BIN="${NODE_BIN:-$(command -v node || true)}"
if [[ "$NODE_BIN" != /* ]]; then NODE_BIN="$(command -v "$NODE_BIN" || true)"; fi
[[ -z "$NODE_BIN" ]] || NODE_BIN="$(readlink -f "$NODE_BIN")"
FLUTTER_BIN="${FLUTTER_BIN:-$(command -v flutter || true)}"
if [[ -z "$FLUTTER_BIN" && -x /home/ubuntu/tools/flutter/bin/flutter ]]; then FLUTTER_BIN=/home/ubuntu/tools/flutter/bin/flutter; fi
if [[ "$FLUTTER_BIN" != /* ]]; then FLUTTER_BIN="$(command -v "$FLUTTER_BIN" || true)"; fi
[[ -z "$FLUTTER_BIN" ]] || FLUTTER_BIN="$(readlink -f "$FLUTTER_BIN")"
API_PORT="${DEV_API_PORT:-${PORT:-3000}}"
WEB_PORT="${DEV_WEB_PORT:-5173}"
export NODE_BIN FLUTTER_BIN API_PORT WEB_PORT
source "$ROOT/scripts/dev-process.sh"
exec 9>"$ROOT/.local/dev.lock"
flock -n 9 || { echo 'Another dev-up/dev-down operation is in progress.' >&2; exit 1; }
failed=false
for name in web api; do
  file="$ROOT/.local/$name.pid"
  [[ -f "$file" ]] || continue
  port="$API_PORT"
  [[ "$name" != web ]] || port="$WEB_PORT"
  if ! dev_read_pidfile "$file"; then
    echo "Leaving malformed $name PID file for manual inspection: $file" >&2
    failed=true
    continue
  fi
  pid="$DEV_PID"
  start="$DEV_START"
  if dev_process_matches "$name" "$pid" "$start"; then
    if dev_process_stop "$name" "$pid" "$start"; then
      if ! dev_wait_for_port_clear "$port"; then
        echo "$name PID $pid stopped, but port $port still listens after the grace period; preserving its record." >&2
        failed=true
      else
        if dev_remove_pidfile "$file" "$pid" "$start"; then
          echo "Stopped verified local $name process $pid; listener closed."
        else
          echo "$name PID file changed after shutdown; leaving it for inspection." >&2
          failed=true
        fi
      fi
    else
      echo "Could not prove shutdown of $name PID $pid; preserving its PID file." >&2
      failed=true
    fi
  elif dev_process_alive "$pid"; then
    echo "Leaving live but unverified $name PID $pid untouched and preserving its PID file." >&2
    failed=true
  elif ! dev_wait_for_port_clear "$port"; then
    echo "$name PID $pid is stale but port $port still listens after the grace period; preserving the record." >&2
    failed=true
  else
    if dev_remove_pidfile "$file" "$pid" "$start"; then
      echo "Removed stale $name PID file; port $port is clear."
    else
      echo "$name PID file changed during stale cleanup; preserving it." >&2
      failed=true
    fi
  fi
done
[[ "$failed" != true ]]

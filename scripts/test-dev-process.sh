#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/scripts/dev-process.sh"
export ROOT
fake_api_pid=''
fake_api_start=''
fake_web_pid=''
fake_web_start=''
api_pid=''
api_start=''
unowned_pid=''
unowned_start=''
pid_test_dir="$(mktemp -d)"

safe_test_signal() {
  local pid="$1" start="$2" signal_name="${3:-SIGTERM}"
  [[ -n "$pid" && -n "$start" ]] || return 0
  python3 - "$pid" "$start" "$signal_name" <<'PY'
import os
import signal
import sys

pid, expected_start, signal_name = int(sys.argv[1]), int(sys.argv[2]), sys.argv[3]
try:
    pidfd = os.pidfd_open(pid, 0)
except ProcessLookupError:
    raise SystemExit(0)
try:
    try:
        with open(f"/proc/{pid}/stat", encoding="ascii") as stat_file:
            rest = stat_file.read().rsplit(") ", 1)[1].split()
    except FileNotFoundError:
        raise SystemExit(0)
    if int(rest[19]) != expected_start:
        raise SystemExit(0)
    signal.pidfd_send_signal(pidfd, getattr(signal, signal_name))
finally:
    os.close(pidfd)
PY
}

cleanup() {
  if [[ -n "$api_pid" && -n "$api_start" ]]; then
    dev_process_stop api "$api_pid" "$api_start" >/dev/null 2>&1 || true
  fi
  safe_test_signal "$fake_web_pid" "$fake_web_start" || true
  safe_test_signal "$fake_api_pid" "$fake_api_start" || true
  safe_test_signal "$unowned_pid" "$unowned_start" || true
  rm -rf "$pid_test_dir"
}
trap cleanup EXIT

printf '123 1\n456 2\n' >"$pid_test_dir/malformed.pid"
if dev_read_pidfile "$pid_test_dir/malformed.pid"; then
  echo 'A multi-line PID file was incorrectly accepted.' >&2
  exit 1
fi
ln -s "$pid_test_dir/malformed.pid" "$pid_test_dir/symlink.pid"
if dev_read_pidfile "$pid_test_dir/symlink.pid"; then
  echo 'A symlink PID file was incorrectly accepted.' >&2
  exit 1
fi

ss() { return 23; }
if dev_wait_for_port_clear 5173 >/dev/null 2>&1; then
  echo 'A failed ss check was incorrectly treated as a clear port.' >&2
  exit 1
fi
unset -f ss

# A Node -e process may mention the expected script path in argv, but is not the API entrypoint.
fake_api_pid="$(cd "$ROOT/server" && (node -e 'setTimeout(() => {}, 60000)' "$ROOT/server/dist/main.js" >/dev/null 2>&1 & echo $!))"
fake_api_start="$(dev_process_start_time "$fake_api_pid")"
sleep 0.1
if dev_process_matches api "$fake_api_pid"; then
  echo 'A Node -e process was incorrectly accepted as the API.' >&2
  exit 1
fi
if dev_process_stop api "$fake_api_pid" "$fake_api_start" 2>/dev/null; then
  echo 'The process manager stopped a non-entrypoint Node process.' >&2
  exit 1
fi
[[ "$(dev_process_start_time "$fake_api_pid")" == "$fake_api_start" ]]
safe_test_signal "$fake_api_pid" "$fake_api_start"
for _ in $(seq 1 20); do dev_process_alive "$fake_api_pid" || break; sleep 0.1; done
if dev_process_alive "$fake_api_pid"; then
  echo 'The test API lookalike did not terminate through its verified pidfd.' >&2
  exit 1
fi
fake_api_pid=''

# A process with Flutter-looking argument text is not the Dart/Flutter tool executable.
fake_web_pid="$(cd "$ROOT/app" && (node -e 'setTimeout(() => {}, 60000)' "$ROOT/tools/flutter_tools.snapshot" run -d web-server --web-hostname 127.0.0.1 --web-port 5173 >/dev/null 2>&1 & echo $!))"
fake_web_start="$(dev_process_start_time "$fake_web_pid")"
sleep 0.1
if dev_process_matches web "$fake_web_pid"; then
  echo 'A Node -e process was incorrectly accepted as Flutter Web.' >&2
  exit 1
fi
if dev_process_stop web "$fake_web_pid" "$fake_web_start" 2>/dev/null; then
  echo 'The process manager stopped a non-Flutter process.' >&2
  exit 1
fi
[[ "$(dev_process_start_time "$fake_web_pid")" == "$fake_web_start" ]]
safe_test_signal "$fake_web_pid" "$fake_web_start"
for _ in $(seq 1 20); do dev_process_alive "$fake_web_pid" || break; sleep 0.1; done
if dev_process_alive "$fake_web_pid"; then
  echo 'The test Web lookalike did not terminate through its verified pidfd.' >&2
  exit 1
fi
fake_web_pid=''

# Verify and stop the actual API executable/entrypoint, not a synthetic argv marker.
api_pid="$(cd "$ROOT/server" && (AUTH_JWT_SECRET='stage1-test-only-secret-with-more-than-32-bytes' \
  SQLITE_DATABASE_PATH=:memory: PORT=0 node "$ROOT/server/dist/main.js" >/dev/null 2>&1 & echo $!))"
for _ in $(seq 1 60); do
  api_start="$(dev_process_start_time "$api_pid" 2>/dev/null || true)"
  if [[ -n "$api_start" ]] && dev_process_matches api "$api_pid" "$api_start"; then break; fi
  sleep 0.1
done
[[ -n "$api_start" ]] && dev_process_matches api "$api_pid" "$api_start"
dev_process_stop api "$api_pid" "$api_start"
! dev_process_alive "$api_pid"
api_pid=''
api_start=''

sleep 60 &
unowned_pid=$!
unowned_start="$(dev_process_start_time "$unowned_pid")"
sleep 0.1
if dev_process_stop api "$unowned_pid" "$unowned_start" 2>/dev/null; then
  echo 'An unrelated process was incorrectly accepted as an owned API process.' >&2
  exit 1
fi
[[ "$(dev_process_start_time "$unowned_pid")" == "$unowned_start" ]]
safe_test_signal "$unowned_pid" "$unowned_start"
for _ in $(seq 1 20); do dev_process_alive "$unowned_pid" || break; sleep 0.1; done
if dev_process_alive "$unowned_pid"; then
  echo 'The unrelated test process did not terminate through its verified pidfd.' >&2
  exit 1
fi
unowned_pid=''
echo 'Development PID ownership, fail-closed port checks, and pidfd shutdown checks passed.'

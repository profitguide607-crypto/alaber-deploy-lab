#!/usr/bin/env bash

# Fail closed: managed services are supported only on Linux with /proc, ss, flock and pidfd.
dev_process_start_time() {
  local pid="$1" stat rest
  [[ -r "/proc/$pid/stat" ]] || return 1
  stat="$(cat "/proc/$pid/stat" 2>/dev/null)" || return 1
  rest="${stat##*) }"
  awk '{print $20}' <<<"$rest"
}

dev_process_alive() {
  local pid="$1" stat rest state
  [[ -r "/proc/$pid/stat" ]] || return 1
  stat="$(cat "/proc/$pid/stat" 2>/dev/null)" || return 1
  rest="${stat##*) }"
  state="$(awk '{print $1}' <<<"$rest")"
  [[ -n "$state" && "$state" != Z && "$state" != X ]]
}

dev_node_path() {
  local node_bin="${NODE_BIN:-$(command -v node || true)}"
  [[ -n "$node_bin" ]] || return 1
  [[ "$node_bin" == /* ]] || node_bin="$(command -v "$node_bin" || true)"
  [[ -n "$node_bin" ]] || return 1
  readlink -f "$node_bin"
}

dev_read_pidfile() {
  local file="$1" content
  DEV_PID=''
  DEV_START=''
  [[ -f "$file" && ! -L "$file" ]] || return 1
  content="$(cat "$file")"
  [[ "$content" =~ ^([1-9][0-9]*)\ ([0-9]+)$ ]] || return 1
  DEV_PID="${BASH_REMATCH[1]}"
  DEV_START="${BASH_REMATCH[2]}"
}

dev_remove_pidfile() {
  local file="$1" expected_pid="$2" expected_start="$3"
  dev_read_pidfile "$file" || return 1
  [[ "$DEV_PID" == "$expected_pid" && "$DEV_START" == "$expected_start" ]] || return 1
  rm -f -- "$file"
}

dev_write_pidfile() {
  local name="$1" pid="$2" file start temporary
  file="$ROOT/.local/$name.pid"
  for _ in $(seq 1 40); do
    start="$(dev_process_start_time "$pid" 2>/dev/null || true)"
    if [[ -n "$start" ]] && dev_process_matches "$name" "$pid" "$start"; then
      temporary="$(mktemp "$ROOT/.local/$name.pid.XXXXXX")"
      chmod 600 "$temporary"
      printf '%s %s\n' "$pid" "$start" >"$temporary"
      if ! ln -T -- "$temporary" "$file"; then
        rm -f -- "$temporary"
        echo "PID file already exists or cannot be published safely: $file" >&2
        return 1
      fi
      rm -f -- "$temporary"
      return 0
    fi
    sleep 0.1
  done
  echo "Could not verify newly started $name process $pid." >&2
  return 1
}

dev_process_matches() {
  local name="$1" pid="$2" expected_start="${3:-}" executable working_directory actual_start node_path
  [[ "$pid" =~ ^[1-9][0-9]*$ && -r "/proc/$pid/cmdline" && -e "/proc/$pid/exe" ]] || return 1
  dev_process_alive "$pid" || return 1
  executable="$(readlink -f "/proc/$pid/exe" 2>/dev/null || true)"
  working_directory="$(readlink "/proc/$pid/cwd" 2>/dev/null || true)"
  actual_start="$(dev_process_start_time "$pid" 2>/dev/null || true)"
  [[ -n "$actual_start" && ( -z "$expected_start" || "$actual_start" == "$expected_start" ) ]] || return 1
  local -a args=()
  mapfile -d '' -t args <"/proc/$pid/cmdline" || return 1
  case "$name" in
    api)
      node_path="$(dev_node_path 2>/dev/null || true)"
      [[ -n "$node_path" && "$executable" == "$node_path" && "$working_directory" == "$ROOT/server" &&
        "${args[1]:-}" == "$ROOT/server/dist/main.js" ]]
      ;;
    web)
      local flutter_bin="${FLUTTER_BIN:-}" flutter_root dart_path dart_vm_path snapshot_path snapshot_index=-1 i
      flutter_root="${flutter_bin%/bin/flutter}"
      [[ -n "$flutter_bin" && "$flutter_root" != "$flutter_bin" ]] || return 1
      dart_path="$(readlink -f "$flutter_root/bin/cache/dart-sdk/bin/dart" 2>/dev/null || true)"
      dart_vm_path="$flutter_root/bin/cache/dart-sdk/bin/dartvm"
      snapshot_path="$flutter_root/bin/cache/flutter_tools.snapshot"
      [[ -n "$dart_path" && ( "$executable" == "$dart_path" || "$executable" == "$dart_vm_path" ) &&
        "$working_directory" == "$ROOT/app" ]] || return 1
      [[ "${args[1]:-}" == "--resolved_executable_name=$flutter_root/bin/cache/dart-sdk/bin/dart" &&
        "${args[2]:-}" == "--executable_name=$flutter_root/bin/cache/dart-sdk/bin/dart" ]] || return 1
      for i in "${!args[@]}"; do
        if [[ "${args[$i]}" == "$snapshot_path" ]]; then snapshot_index=$i; break; fi
      done
      (( snapshot_index == 4 )) || return 1
      [[ "${args[$((snapshot_index + 1))]:-}" == run &&
        "${args[$((snapshot_index + 2))]:-}" == -d &&
        "${args[$((snapshot_index + 3))]:-}" == web-server &&
        "${args[$((snapshot_index + 4))]:-}" == --web-hostname &&
        "${args[$((snapshot_index + 5))]:-}" == 127.0.0.1 &&
        "${args[$((snapshot_index + 6))]:-}" == --web-port &&
        "${args[$((snapshot_index + 7))]:-}" == "${WEB_PORT:-5173}" ]] || return 1
      for i in "${!args[@]}"; do
        if (( i > snapshot_index + 7 )) && [[ "${args[$i]}" == --web-port || "${args[$i]}" == --web-hostname ]]; then return 1; fi
      done
      ;;
    *) return 1 ;;
  esac
}

dev_port_check() {
  local port="$1" output
  [[ "$port" =~ ^[0-9]{1,5}$ ]] || return 2
  (( 10#$port > 0 && 10#$port < 65536 )) || return 2
  command -v ss >/dev/null 2>&1 || return 2
  output="$(ss -H -ltn "sport = :$port" 2>/dev/null)" || return 2
  [[ -n "$output" ]] && return 0
  return 1
}

dev_port_has_listener() {
  dev_port_check "$1"
}

dev_wait_for_port_clear() {
  local port="$1" status
  for _ in $(seq 1 20); do
    if dev_port_check "$port"; then
      sleep 0.25
    else
      status=$?
      if (( status == 1 )); then return 0; fi
      echo "Cannot verify whether port $port is clear; preserving process record." >&2
      return 1
    fi
  done
  return 1
}

dev_process_owns_listener() {
  local pid="$1" port="$2" output
  [[ "$pid" =~ ^[1-9][0-9]*$ && "$port" =~ ^[0-9]{1,5}$ ]] || return 1
  (( 10#$port > 0 && 10#$port < 65536 )) || return 1
  command -v ss >/dev/null 2>&1 || return 1
  output="$(ss -H -ltnp "sport = :$port" 2>/dev/null || true)"
  grep -Eq "pid=${pid}," <<<"$output"
}

dev_process_stop() {
  local name="$1" pid="$2" start="$3" signal_helper="$ROOT/scripts/dev-signal.py"
  if ! dev_process_matches "$name" "$pid" "$start"; then
    echo "Not stopping $name PID $pid: executable identity, command, project directory or start time did not match." >&2
    return 1
  fi
  python3 "$signal_helper" "$pid" "$start" "$name" "$ROOT" "${FLUTTER_BIN:-}" "${WEB_PORT:-5173}" TERM || return 1
  for _ in $(seq 1 20); do
    if ! dev_process_alive "$pid"; then return 0; fi
    sleep 0.25
  done
  if ! dev_process_matches "$name" "$pid" "$start"; then
    echo "$name PID $pid is still alive but its identity changed; refusing further signals." >&2
    return 1
  fi
  python3 "$signal_helper" "$pid" "$start" "$name" "$ROOT" "${FLUTTER_BIN:-}" "${WEB_PORT:-5173}" KILL || return 1
  for _ in $(seq 1 20); do
    if ! dev_process_alive "$pid"; then return 0; fi
    sleep 0.25
  done
  if ! dev_process_matches "$name" "$pid" "$start"; then
    echo "$name PID $pid remains alive after identity changed; refusing further signals." >&2
    return 1
  fi
  echo "Owned $name process $pid did not exit after TERM/KILL." >&2
  return 1
}

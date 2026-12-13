#!/usr/bin/env python3
"""Signal a verified Linux process through pidfd, avoiding PID-reuse signalling."""
import os
import shutil
import signal
import sys


def proc_identity(pid: int) -> tuple[str, str, list[str], str]:
    raw_stat = open(f"/proc/{pid}/stat", encoding="utf-8").read()
    fields_after_comm = raw_stat.rsplit(")", 1)[1].split()
    start_time = fields_after_comm[19]
    executable = os.path.realpath(f"/proc/{pid}/exe")
    working_directory = os.readlink(f"/proc/{pid}/cwd")
    command_line = open(f"/proc/{pid}/cmdline", "rb").read().split(b"\0")
    arguments = [item.decode("utf-8", errors="surrogateescape") for item in command_line if item]
    return start_time, executable, arguments, working_directory


def matches(pid: int, start: str, name: str, root: str, flutter_bin: str, web_port: str) -> bool:
    actual_start, executable, args, cwd = proc_identity(pid)
    if actual_start != start:
        return False
    if name == "api":
        node_bin = os.environ.get("NODE_BIN") or shutil.which("node")
        return bool(node_bin) and executable == os.path.realpath(node_bin) and cwd == os.path.join(root, "server") and len(args) > 1 and args[1] == os.path.join(root, "server", "dist", "main.js")
    if name != "web" or not flutter_bin.endswith("/bin/flutter"):
        return False
    flutter_root = flutter_bin[: -len("/bin/flutter")]
    dart_script = os.path.join(flutter_root, "bin/cache/dart-sdk/bin/dart")
    dart_path = os.path.realpath(dart_script)
    dart_vm = os.path.join(flutter_root, "bin/cache/dart-sdk/bin/dartvm")
    snapshot = os.path.join(flutter_root, "bin/cache/flutter_tools.snapshot")
    if executable not in (dart_path, dart_vm) or cwd != os.path.join(root, "app"):
        return False
    if args[1:3] != [f"--resolved_executable_name={dart_script}", f"--executable_name={dart_script}"]:
        return False
    try:
        index = args.index(snapshot)
    except ValueError:
        return False
    if index != 4 or args[index + 1 : index + 8] != [
        "run", "-d", "web-server", "--web-hostname", "127.0.0.1", "--web-port", web_port
    ]:
        return False
    if any(value in ("--web-hostname", "--web-port") for value in args[index + 8 :]):
        return False
    return True


if len(sys.argv) != 8:
    raise SystemExit("Usage: dev-signal.py PID START_TICKS api|web ROOT FLUTTER_BIN WEB_PORT TERM|KILL")

pid = int(sys.argv[1])
expected_start, name, root, flutter_bin, web_port, signal_name = sys.argv[2:]
signum = {"TERM": signal.SIGTERM, "KILL": signal.SIGKILL}.get(signal_name)
if signum is None:
    raise SystemExit("Signal must be TERM or KILL")
if not hasattr(os, "pidfd_open") or not hasattr(signal, "pidfd_send_signal"):
    raise SystemExit("Linux pidfd signalling is required; refusing unsafe PID-only signal")

fd = os.pidfd_open(pid, 0)
try:
    if not matches(pid, expected_start, name, root, flutter_bin, web_port):
        raise SystemExit("Process identity changed; refusing to signal")
    signal.pidfd_send_signal(fd, signum)
finally:
    os.close(fd)

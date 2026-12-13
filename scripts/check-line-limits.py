#!/usr/bin/env python3
"""Warn on long source files and fail before a file reaches 500 lines."""
from pathlib import Path
import os
import sys

ROOT = Path(os.environ.get("LINE_LIMITS_ROOT") or Path(__file__).resolve().parents[1]).resolve()
ROOTS = (ROOT / "app", ROOT / "server", ROOT / "scripts", ROOT / ".githooks")
EXTENSIONS = {".dart", ".ts", ".tsx", ".js", ".mjs", ".cjs", ".py", ".sh"}
EXCLUDED = {".git", "node_modules", "dist", "build", ".dart_tool", ".pub-cache", "coverage"}
WARNING_AT = 450
BLOCK_AT = 500


def source_files():
    for base in ROOTS:
        if not base.exists():
            continue
        for path in base.rglob("*"):
            if not path.is_file() or path.suffix.lower() not in EXTENSIONS:
                continue
            if any(part in EXCLUDED for part in path.parts):
                continue
            # Only the hash-checked upstream dependency is exempt, not app code.
            if path.is_relative_to(ROOT / "app/third_party/riverpod"):
                continue
            yield path


def main() -> int:
    warnings = []
    blocked = []
    for path in sorted(source_files()):
        try:
            count = sum(1 for _ in path.open(encoding="utf-8"))
        except UnicodeDecodeError:
            print(f"ERROR: cannot read source as UTF-8: {path.relative_to(ROOT)}", file=sys.stderr)
            return 2
        relative = path.relative_to(ROOT)
        if count >= BLOCK_AT:
            blocked.append((relative, count))
        elif count >= WARNING_AT:
            warnings.append((relative, count))

    for path, count in warnings:
        print(f"WARNING: {path} has {count} lines (review/refactor; warning threshold is >={WARNING_AT}).")
    for path, count in blocked:
        print(f"BLOCKED: {path} has {count} lines (hard limit is <{BLOCK_AT}).", file=sys.stderr)
    if blocked:
        print(f"Line-limit check failed: {len(blocked)} file(s) must be split below {BLOCK_AT} lines.", file=sys.stderr)
        return 1
    if warnings:
        print(f"Line-limit check passed with {len(warnings)} warning(s); files remain below {BLOCK_AT} lines.")
    else:
        print(f"Line-limit check passed: all source files are at most {WARNING_AT} lines.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
SERVER_ONLY=false
for arg in "$@"; do
  case "$arg" in
    --server-only) SERVER_ONLY=true ;;
    *) echo "Usage: $0 [--server-only]" >&2; exit 2 ;;
  esac
done

if ! command -v node >/dev/null 2>&1; then echo 'Node.js is required (CI uses Node 22).' >&2; exit 1; fi
node -e 'const [major,minor]=process.versions.node.split(".").map(Number); if(major<22) process.exit(1)' || {
  echo "Node.js 22 or newer is required; found $(node --version)." >&2; exit 1;
}
FLUTTER_BIN=''
FLUTTER_VERSION='not installed (server-only)'
if ! $SERVER_ONLY; then
  FLUTTER_BIN="${FLUTTER_BIN:-$(command -v flutter || true)}"
  if [[ -z "$FLUTTER_BIN" && -x /home/ubuntu/tools/flutter/bin/flutter ]]; then
    FLUTTER_BIN=/home/ubuntu/tools/flutter/bin/flutter
  fi
  if [[ -z "$FLUTTER_BIN" || ! -x "$FLUTTER_BIN" ]]; then
    echo 'Flutter SDK not found. Set FLUTTER_BIN or use --server-only.' >&2; exit 1
  fi
  FLUTTER_VERSION="$("$FLUTTER_BIN" --version | sed -n '1s/.*Flutter \([^ ]*\).*/\1/p')"
  if [[ "$FLUTTER_VERSION" != '3.47.7' ]]; then
    echo "Expected Flutter 3.47.7 (CI-pinned); found ${FLUTTER_VERSION:-unknown}." >&2; exit 1
  fi
fi

mkdir -p "$ROOT/.local"
chmod 700 "$ROOT/.local"
if [[ ! -d "$ROOT/server/node_modules" ]]; then
(cd "$ROOT/server" && npm ci --no-audit --no-fund)
fi
if ! $SERVER_ONLY; then (cd "$ROOT/app" && "$FLUTTER_BIN" pub get); fi

ENV_FILE="$ROOT/.local/dev.env"
if [[ ! -f "$ENV_FILE" ]]; then
  API_PORT="${DEV_API_PORT:-3000}"
  WEB_PORT="${DEV_WEB_PORT:-5173}"
  SECRET="$(openssl rand -hex 32)"
  cat > "$ENV_FILE" <<EOF
NODE_ENV=development
PORT=$API_PORT
DEV_API_PORT=$API_PORT
DEV_WEB_PORT=$WEB_PORT
SQLITE_DATABASE_PATH=$ROOT/.local/alaber-dev.sqlite
AUTH_JWT_SECRET=$SECRET
CORS_ORIGINS=http://localhost:$WEB_PORT,http://127.0.0.1:$WEB_PORT
EXTERNAL_CONNECTOR_ENABLED=false
EOF
  chmod 600 "$ENV_FILE"
fi

echo "Local environment ready. Flutter $FLUTTER_VERSION / Node $(node --version)."
echo "Private config: .local/dev.env (0600); local DB: .local/alaber-dev.sqlite; connector: disabled."
echo 'Bootstrap adds no external/demo/production data; migrations create baseline companies/accounts/warehouses and closed guest principals. No active users, products or orders are seeded.'
if $SERVER_ONLY; then echo 'Next: bash scripts/dev-check.sh --server-only, then bash scripts/dev-up.sh --api-only.'; else echo 'Next: bash scripts/dev-check.sh, then bash scripts/dev-up.sh.'; fi

#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FLUTTER_ONLY=false
SERVER_ONLY=false
BUILD_ANDROID=false
for arg in "$@"; do
  case "$arg" in
    --flutter-only) FLUTTER_ONLY=true ;;
    --server-only) SERVER_ONLY=true ;;
    --android) BUILD_ANDROID=true ;;
    *) echo "Usage: $0 [--server-only|--flutter-only] [--android]" >&2; exit 2 ;;
  esac
done
if $FLUTTER_ONLY && $SERVER_ONLY; then echo 'Choose one of --flutter-only or --server-only.' >&2; exit 2; fi

if ! $FLUTTER_ONLY; then
  echo '== Server: TypeScript lint =='
  (cd "$ROOT/server" && npm run lint)
  echo '== Server: unit and API tests =='
  (cd "$ROOT/server" && npm test)
fi
if ! $SERVER_ONLY; then
  FLUTTER_BIN="${FLUTTER_BIN:-$(command -v flutter || true)}"
  if [[ -z "$FLUTTER_BIN" && -x /home/ubuntu/tools/flutter/bin/flutter ]]; then
    FLUTTER_BIN=/home/ubuntu/tools/flutter/bin/flutter
  fi
  if [[ -z "$FLUTTER_BIN" || ! -x "$FLUTTER_BIN" ]]; then echo 'Flutter SDK unavailable; run scripts/dev-bootstrap.sh.' >&2; exit 1; fi
  echo '== Flutter: analyze =='
  (cd "$ROOT/app" && "$FLUTTER_BIN" analyze)
  echo '== Flutter: tests =='
  (cd "$ROOT/app" && "$FLUTTER_BIN" test)
  echo '== Flutter: Web release =='
  (cd "$ROOT/app" && "$FLUTTER_BIN" build web --release)
  if $BUILD_ANDROID; then
    if [[ -z "${ANDROID_HOME:-}${ANDROID_SDK_ROOT:-}" ]]; then
      echo 'Android SDK is not configured. Android build is available in CI or after installing the SDK.' >&2
      exit 2
    fi
    echo '== Flutter: Android release APK =='
    (cd "$ROOT/app" && "$FLUTTER_BIN" build apk --release)
  fi
fi
echo 'All requested local checks passed.'

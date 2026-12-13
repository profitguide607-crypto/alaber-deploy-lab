#!/usr/bin/env bash
# Free owner-machine alternative to hosted Actions. Metadata/runtime acceptance
# only; never create sales, accounting entries, demo customers or other business.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ABI="${1:-x86_64}"
case "$ABI" in arm64-v8a|armeabi-v7a|x86_64) ;; *) echo 'Use arm64-v8a, armeabi-v7a or x86_64' >&2; exit 2;; esac
for tool in git node npm python3 flutter adb java; do command -v "$tool" >/dev/null || { echo "Missing prerequisite: $tool" >&2; exit 2; }; done
cd "$ROOT"
test -z "$(git status --porcelain)" || { echo 'Use a clean source checkout; no files will be reset or overwritten.' >&2; exit 2; }
test -n "${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}" || { echo 'Configure the installed Android SDK first.' >&2; exit 2; }
if [ -n "${2:-}" ]; then export ANDROID_SERIAL="$2"; fi
adb get-state >/dev/null
SOURCE_SHA="$(git rev-parse HEAD)"
REPORT_DIR="$(mktemp -d "${TMPDIR:-/tmp}/alaber-private-mobile-probe.XXXXXX")"
# Keep the bounded reports on failure; this script never removes user/workspace data.
printf 'source_commit=%s\nreports=%s\n' "$SOURCE_SHA" "$REPORT_DIR"
(cd server && npm ci --no-audit --no-fund && npx tsc --noEmit)
(cd app && flutter pub get && flutter analyze --no-pub)
node scripts/check-clean-product-source.mjs
python3 scripts/check-line-limits.py
python3 scripts/prepare-native-sqlite.py --app-dir app --report "$REPORT_DIR/flutter-sqlite.json"
python3 scripts/prepare-mobile-host.py --abis "$ABI" --report "$REPORT_DIR/mobile-runtime.json"
export ALABER_MOBILE_HOST_MANIFEST_SHA256
ALABER_MOBILE_HOST_MANIFEST_SHA256="$(node -e 'process.stdout.write(JSON.parse(require("fs").readFileSync(process.argv[1])).manifest_sha256)' "$REPORT_DIR/mobile-runtime.json")"
export ALABER_OFFLINE_REVIEW=true
case "$ABI" in arm64-v8a) TARGET=android-arm64;; armeabi-v7a) TARGET=android-arm;; x86_64) TARGET=android-x64;; esac
cd app/android
./gradlew :app:externalNativeBuildDebug :app:assembleDebug :app:assembleDebugAndroidTest \
  -Ptarget-platform="$TARGET" -Pdisable-abi-filtering=true --no-daemon --stacktrace \
  2>&1 | tee "$REPORT_DIR/build.txt"
./gradlew :app:connectedDebugAndroidTest -Ptarget-platform="$TARGET" -Pdisable-abi-filtering=true \
  -Pandroid.testInstrumentationRunnerArguments.class=com.alaber.app.MobileHostRuntimeTest \
  --no-daemon --stacktrace 2>&1 | tee "$REPORT_DIR/device-test.txt"
printf '\nprobe_completed=true; production_ready=false; business_authority=false\n'

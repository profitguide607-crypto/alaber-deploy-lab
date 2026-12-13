# EV-PH0 — Verification Evidence (single pass, one SHA)

Runner: GitHub-ready Linux x86_64 sandbox, Node 22.23.4, npm 10.9.9, JDK 21.0.12,
Flutter 3.47.8 / Dart 3.13.7, 2 vCPU / 1.98 GB RAM.

| # | Gate | Command | Result | Evidence |
|---|---|---|---|---|
| 1 | Install | `npm ci --no-audit --no-fund` | PASS — 105 packages | `server-tests.log` §01 |
| 2 | Dependency audit | `npm audit --audit-level=high` | PASS — **0 vulnerabilities** | §02 |
| 3 | Type-check | `npm run lint` (tsc --noEmit) | PASS — exit 0 | §03 |
| 4 | Build | `npm run build` (tsc build) | PASS — exit 0 | §04 |
| 5 | Server tests | `npm test` | PASS — **191 tests, 191 pass, 0 fail** | §05 |
| 6 | Release scripts | `node --test scripts/test-production-release.mjs` | PASS — **8/8** | §06 |
| 7 | Line limits | `python3 scripts/check-line-limits.py` | PASS — 9 warnings, 0 blocked | §07 |
| 8 | Secret scan | regex ≥12-char values in `server/src` + `app/lib` | PASS — **0 hits** | §08 |
| 9 | Flutter deps | `flutter pub get` | PASS | `flutter-pass2.log` |
| 10 | Flutter tests | `flutter test --coverage --concurrency=1` | RUNNING (see note) | `EV-PH0-FLUTTER-partial.log` |
| 11 | Security headers | `node --test test/security-headers.test.mjs` | PASS — **7/7** | §10 |
| 12 | Listen host | `node --test test/http-security-config.test.mjs` | PASS — **3/3** | §10 |

Note on item 10: the analyzer and the test runner each need ~1.5 GB; on a 1.98 GB
box the analysis server was OOM-killed (`code -9`), so the pass was re-ordered to
run tests first with `--concurrency=1`. This is an environment constraint, not a
project defect; the same suites run on the `ubuntu-latest` CI runner with 7 GB.

## Security hardening verified in this pass

| Test | Assertion |
|---|---|
| full header set | 7 baseline headers present on every response |
| no HSTS outside prod | `Strict-Transport-Security` absent when not production |
| capability lockdown | camera/mic/geo/payment/usb/accelerometer all `=()` |
| API CSP | `default-src 'none'`, no `unsafe-eval`/`unsafe-inline` |
| report-only rollout | policy emitted under `-Report-Only`, not enforced |
| Flutter Web CSP | only `'wasm-unsafe-eval'` granted, for SQLite WASM |
| hook wiring | `onSend` applies exactly 8 headers and passes payload through |
| listen host | `127.0.0.1` in dev/test, `0.0.0.0` in prod, `HOST` override |

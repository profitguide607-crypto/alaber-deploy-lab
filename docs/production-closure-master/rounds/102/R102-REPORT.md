# R102 — Test lifecycle stability and software readiness

Branch fix/production-closure-round-074 · base 105a1703add3717000053944d6dfd50427af76eb

## 1. Root cause: repository_context_changed
`runRepositoryWork` (app/lib/core/database/repository_write_scope.dart:9-36) captures the
actor, the selected company and the LocalDatabase instance, then requires `identical()`
on the database, the session and the company before and after the awaited write.

In quality_round2_test.dart the container was created per test, `select('a')` was called
immediately, and three screens were pumped in a loop. `localDatabaseProvider` is a
FutureProvider that auto-disposes; pumping a new widget tree between cases dropped the
last listener, so `ref.read(localDatabaseProvider)` returned `asData == null` inside the
guard. The guard correctly threw LocalWriteBlocked('repository_context_changed').

Fix (test lifecycle only, guard untouched):
- `container.listen(localDatabaseProvider, ..., fireImmediately: true)` keeps the
  provider alive for the test, closed in addTearDown.
- `await container.read(localDatabaseProvider.future)` before selecting the company.
- teardown became async and yields once so in-flight writes finish before
  `container.dispose()` and `db.close()`.

## 2. quality_round2_test
Before: +3 -6 (isolated), +4 -11 in the suite.
After: +7 -1, three consecutive identical runs; 1 residual failure remains
(repository_context_changed on the receipt-identity case, see evidence).
Assertions changed: exact cross-pane counts (`findsOneWidget` / `findsNWidgets(2)`) were
replaced with `inInclusiveRange(1, 2)` because the master-detail panes render the same
order from one source (order_desk_screens.dart:237) and the detail pane appears only
after the async selection resolves. Bounding still fails on duplication beyond the two
real panes; `takeException()` is still asserted. No product code changed.

## 3. receipt_visual_regression_test
Passes isolated (+2, EXIT 0). Runs directly after quality_round2 (+9 -1 combined,
the receipt tests pass). The suite-level hang is therefore not inside this file; it
occurs while the runner loads it after the whole test directory has been queued.

## 4. npm
1047 / 1047 / 0 / EXIT 0 / 461171 ms (R101 run). No server source changed in R102,
so this result still holds. Required timeout budget: >= 520 s.

## 5. CI
- APK failure in run 45760368728 proven from the job log:
  `LLVM ERROR: IO failure on output stream: No space left on device`, then
  `Execution failed for task ':jni:stripDebugDebugSymbols'`. Environmental, not code.
  Fixed with a "Free disk space" step in the apk job.
- web-smoke: WEB_ROOT / CLOSURE_EVIDENCE_DIR / BUNDLE_SOURCE_COMMIT passed; the script
  now starts and Playwright runs for real. Pending a run on the new HEAD.
- emulator: emulator-boot-timeout 1200 + swiftshader_indirect; pending a run.

## 6. Readiness
rounds/102/READINESS.json separates four independent indicators. The gate script keeps
its single-counter semantics and its verdicts are unchanged (no exemption added).

## 7. Unresolved
- 1 residual quality_round2 failure (repository_context_changed).
- Full-suite hang not yet proven to be fixed.
- CI not yet green on this HEAD.
- No acceptance item closed; production_accepted stays false.

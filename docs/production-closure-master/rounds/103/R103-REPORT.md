# R103 — Flutter stability closure attempt and CI proof

Branch fix/production-closure-round-074 · base and verified remote 5fc386a839cb71c0d922ba4621acb58957cc46ee
No closure item marked complete. TASKS.json untouched. production_accepted = false.

## 1. git verification
LOCAL == REMOTE == 5fc386a839cb71c0d922ba4621acb58957cc46ee (git ls-remote).
main untouched. R101/R102 reports and READINESS.json intact.

## 2. receipt identity — NOT FIXED (0/3)
Test: `receipt identity follows edited company file and is scoped per company`
(quality_round2_test.dart:108). Exception: `Bad state: repository_context_changed`.

Three lifecycle fixes were applied to the TEST only, each re-run 3x:
  1. keep `localDatabaseProvider` alive via `c.listen(..., fireImmediately: true)`
     + `await c.read(localDatabaseProvider.future)`  -> +0 -1, +0 -1, +0 -1
  2. additionally pin `sessionProvider` with `_Owner.new` and await its future
                                                     -> +0 -1, +0 -1, +0 -1
  3. additionally keep `companyProfileRepositoryProvider` alive
                                                     -> +0 -1, +0 -1, +0 -1
Logs: evidence/rid-{1,2,3}.log, evidence/rid2-{1,2,3}.log

The third attempt was based on a wrong premise: `companyProfileRepositoryProvider`
(app/lib/features/account/company_profile_repository.dart:184) is a plain `Provider`,
not an autoDispose provider, so no keepalive was needed.

Residual unknown: it is NOT proven whether the guard throws at
repository_write_scope.dart:31 (before the work) or at :33-35 (after it). Both produce
the same message. Without that discriminator the remaining cause cannot be named.
The guard itself was never modified.

## 3. Guard is still enforced (new test)
app/test/core/repository_write_guard_test.dart — `guard rejects a company switch that
lands mid-write`:
  flutter test test/core/repository_write_guard_test.dart -> +1 All tests passed, EXIT 0
Log: evidence/guard-test.log
It starts a runRepositoryWork whose work blocks, switches selectedCompanyProvider from
'a' to 'b' while the work is in flight, releases it, and asserts `throwsA(isA<LocalWriteBlocked>())`.
This proves the R102/R103 test-side changes did not weaken the guard.

## 4. Full-suite hang — root cause located, NOT receipt_visual_regression_test
Bisection (each run wrapped in timeout, log kept):
  test/widget_test.dart          -> EXIT 0, +3 All tests passed   (evidence/bisect-widget.log)
  test/core/ (whole directory)   -> EXIT 124 HANG, +28 -8         (evidence/bisect-core.log)
  flutter test test/ --concurrency=1 -> stalled at +31 -8, last line
     "loading .../test/widget_test.dart", never reached EXIT=   (evidence/full-c1.log)

Conclusion: the hang is inside `test/core/`, at or immediately after 28 passing and
8 failing tests. `widget_test.dart` runs clean on its own, and
`receipt_visual_regression_test.dart` passes both isolated (+2, EXIT 0,
evidence/receipt-visual.log) and directly after quality_round2 (+9 -1). The earlier
assumption that the receipt file was the culprit was wrong.

Not yet identified: the single file inside test/core/ that stalls. The batch aborts
before printing which of its files is current.

## 5. flutter analyze / line-limits
flutter analyze --no-pub -> No issues found!, EXIT 0        (evidence/analyze.txt)
check-line-limits.py -> EXIT 0, 0 BLOCKED, 39 WARNING     (evidence/line-limits.txt)

## 6. npm
No server source, dependency or config changed in R103. The R101 result
(1047/1047/0, EXIT 0, 461171 ms) is kept as historical evidence and is NOT presented
as an R103 run.

## 7. CI on 5fc386a — run 45764969412
  server    success  2026-11-26T06:02:49Z
  web       success  2026-11-26T06:00:28Z
  surge     success  2026-11-26T06:00:42Z
  apk       success  2026-11-26T06:10:22Z   <-- ENOSPC fix proven on a real run
  web-smoke failure  2026-11-26T06:01:59Z
  emulator  in_progress
APK: the "Free disk space" step resolved the LLVM "No space left on device" failure in
:jni:stripDebugDebugSymbols. No new Gradle error appeared.
web-smoke: still failing after the WEB_ROOT/CLOSURE_EVIDENCE_DIR/BUNDLE_SOURCE_COMMIT
fix, so the env-var gap was necessary but not sufficient. Job 139724467441 log
extraction returned no matching lines, so the next cause is UNCONFIRMED.
emulator: not finished at report time; not counted as success.

## 8. Assertion change review (inInclusiveRange(1,2))
The bound was introduced because the approvals screen is master-detail and both panes
render the same order from the single source at order_desk_screens.dart:237, with the
detail pane appearing only after the async selection resolves.
It does NOT hide a real duplication defect: any third copy still fails the upper bound,
and `expect(tester.takeException(), isNull)` still guards rendering. No product
guarantee was removed.

## 9. R102 changes reviewed
closure-ci.yml: WEB_ROOT/CLOSURE_EVIDENCE_DIR added, emulator boot budget 1200 and
swiftshader, "Free disk space" added to the apk job. No continue-on-error, no `|| echo`,
no test removed, gates not relaxed.
check-production-closure-master.mjs: only the `software` mode name and a read-only
`blocker_counts` field were added; preview/production verdicts are unchanged
(36 / 36 / 86).

## 10. Readiness
See READINESS.json. Four indicators stay separate.

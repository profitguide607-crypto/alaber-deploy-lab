# RPT-0 — Phase PH-0 (Baseline Truth) — closure report

- Phase: **PH-0**
- Verdict: **PARTIAL** — server side CLOSED, client side blocked by runner RAM
- Commit: `092ac11` (+ this report)
- Runner: Linux x86_64, 2 vCPU / 1.98 GB, Node 22.23.4, Flutter 3.47.8

## Gate results

| Gate | Requirement | Result |
|---|---|---|
| G-0.1 Repository exists | private repo, main protected | **PASS** (private verified by API) |
| G-0.2 Immutable SHA | one commit as baseline | **PASS** `ba6143c` |
| G-0.3 License | LICENSE file at root | **PASS** (proprietary, 7 clauses) |
| G-0.4 Server green | install, audit, lint, build, test | **PASS** 191/191, 0 vulnerabilities |
| G-0.5 Release scripts | production release + artifacts | **PASS** 8/8 |
| G-0.6 Guardrails | line limits, secret scan | **PASS** 9 warnings, 0 secrets |
| G-0.7 Client green | analyze + test + build web | **NOT CLOSED** — analyzer OOM on 2 GB |
| G-0.8 CI exists and has steps | no empty `steps: []` | **PASS** — `closure-gate.yml`, 3 jobs |

## Why G-0.7 is not closed here

`flutter analyze` starts a Dart analysis server that reserves ~1.5 GB before it
emits a single diagnostic; the box has 1.98 GB total and no swap. The kernel
killed it with signal 9 (`analysis server exited with code -9`). The test runner
was re-ordered first with `--concurrency=1` and was still executing when this
report was written.

This is a **runner capacity** limit, not a project defect. The remedy is already
committed: `.github/workflows/closure-gate.yml` job `flutter` runs the identical
three commands on `ubuntu-latest` (7 GB, 4 vCPU). Pushing any commit triggers it.

## Non-blocking items carried forward

| NB | Item | Owner | Closes in |
|---|---|---|---|
| NB-003 | no git history before import | repo owner | closed by `ba6143c` |
| NB-009 | analyzer OOM on 2 GB runner | CI | PH-0 CI run |
| NB-010 | 9 files between 450–500 lines | tech lead | PH-2 |
| NB-011 | proprietary license not counsel-reviewed | product owner | before distribution |

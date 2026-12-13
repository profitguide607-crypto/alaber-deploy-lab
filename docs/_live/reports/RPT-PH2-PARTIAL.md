# RPT-PH-2 (partial) — Local-first engine

Status: **IN-PROGRESS** — engine landed and green, adoption not started.

## Evidence
Command (from `app/`): `flutter test test/core/local_first/local_first_engine_test.dart`
Result: `00:00 +50: All tests passed!` — exit 0.
Log: `docs/_live/evidence/EV-PH2-LF-ENGINE-50.log`

## Coverage of the five extraction gaps

| # | Gap before | Closed | How it is proven |
|---|---|---|---|
| 1 | `local_database_schema.dart` = 27 lines, one table | ✅ | 23 domain tables + 1 ledger created; test asserts exact set |
| 2 | no client-side migrations (`app/lib` had none) | ✅ | `MigrationRunner` ledger with SHA-256 checksum; test mutates a migration and expects `LfSchemaMismatch` |
| 3 | no standalone outbox (relied on `sync_engine.dart`, 157 lines) | ✅ | `OutboxStore` + `OutboxWorker`; 20 outbox/worker cases |
| 4 | no app-side conflict resolution | ✅ | `ConflictResolver`, 4 policies, both payloads persisted; 9 cases |
| 5 | no typed round-trip contract | ◐ | `canonicalJson` + `requestHashOf` give a stable hash both sides can compute; the Dart↔TS codegen is still missing |

## Bugs this work found in itself (fixed, not hidden)

1. `lf_schema_migrations` was declared both in `lfSchemaV1` and in
   `MigrationRunner._ensureLedger()` → migration 1 failed with
   `table lf_schema_migrations already exists`. Removed from the schema list.
2. `OutboxSendResult.applied` left the final field `serverPayload` uninitialised
   → compile error. Initialised to null.
3. Two of my own test assertions were wrong, not the code:
   `claim(now: later)` *should* return the row (it was never scheduled ahead),
   and `drainUntilEmpty` *should* exit after one attempt because backoff moves the
   row out of the due window. Both tests corrected with the reason in a comment.

## Not closed in PH-2

- `DioOutboxTransport` adapter (interface exists; mapping to `sync_engine` is not written).
- Moving the 22 legacy repositories onto `OutboxStore` — until this happens the app
  still writes through the old path, so the engine is proven but not yet load-bearing.
- `sqlite3_flutter_libs ^0.6.0+eol` still in `pubspec.yaml`.

Because adoption is at zero, the platform score does not move for this phase yet.

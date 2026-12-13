# PH-2 — Local-first engine extraction (in progress)

The local-first logic was spread over 22 files / 3,058 lines in three folders
(`core/local_offline` 755, `core/database` 1,431, `core/sync` 872) with the schema
declared as a 27-line table and no migrations at all on the client. This phase
gives it one home with one contract.

## Landed

| File | Lines | Purpose |
|---|---:|---|
| `core/local_first/lf_schema.dart` | 175 | canonical 24-table schema, versioned as code |
| `core/local_first/canonical_json.dart` | 26 | deterministic hashing for idempotency |
| `core/local_first/migration_runner.dart` | 138 | checksum ledger, transactional apply |
| `core/local_first/outbox_store.dart` | 330 | durable queue, leases, backoff, dead letters |
| `core/local_first/outbox_worker.dart` | 205 | ordered drain, failure classification |
| `core/local_first/conflict_resolver.dart` | 250 | 4 policies, both payloads preserved |
| `core/local_first/ledger_guard.dart` | 150 | double-entry validation before queueing |
| `test/core/local_first/local_first_engine_test.dart` | 620 | 45 cases |

## Decisions worth defending

1. **Money is `INTEGER` minor units everywhere.** No float appears in the local
   schema; a `CHECK` rejects a negative amount at the storage layer so a bug in
   one repository cannot corrupt the ledger.
2. **A journal line has exactly one direction**, enforced by a table `CHECK`, not
   by application code. Writing both is how a "fix" gets made at 2 AM.
3. **`operation_id` is the outbox primary key.** Reusing an id with a different
   payload throws instead of silently becoming a second write.
4. **Leases, not locks.** An expired lease is requeued without spending an
   attempt, because a process that died mid-send proved nothing.
5. **Permanent rejections dead-letter on the first pass.** Retrying a validation
   error five times is five identical round trips and a slower failure.
6. **Auth failure stops the pass** rather than burning the queue against an
   expired token.
7. **Financial conflicts are `manual`.** Auto-merging a journal entry or an
   invoice is how books stop reconciling.
8. **Server `null` is not overwritten by a client value** in field merge: a null
   from the server is usually a redaction, and resurrecting it locally is a leak.

## Still open in PH-2

- A `DioOutboxTransport` adapter mapping the existing `sync_engine` HTTP contract
  onto `OutboxSendResult` (the interface is in place; the adapter is not).
- Migration of the 22 legacy repositories onto `OutboxStore`.
- `sqlite3_flutter_libs ^0.6.0+eol` replacement before web release.

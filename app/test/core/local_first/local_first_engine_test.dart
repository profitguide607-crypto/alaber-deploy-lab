import 'package:app/core/local_first/canonical_json.dart';
import 'package:app/core/local_first/conflict_resolver.dart';
import 'package:app/core/local_first/ledger_guard.dart';
import 'package:app/core/local_first/lf_schema.dart';
import 'package:app/core/local_first/migration_runner.dart';
import 'package:app/core/local_first/outbox_store.dart';
import 'package:app/core/local_first/outbox_worker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/common.dart';
import 'package:sqlite3/sqlite3.dart';

part 'local_first_engine_groups.dart';

CommonDatabase _open() {
  final db = sqlite3.openInMemory();
  MigrationRunner.configure(db);
  return db;
}

int _count(CommonDatabase db, String table) =>
    (db.select('SELECT COUNT(*) AS n FROM $table').first['n']! as num).toInt();

void main() {
  group('MigrationRunner', () {
    test('installs every table in one pass and records the checksum', () {
      final db = _open();
      final runner = MigrationRunner(db);
      expect(runner.appliedVersion, 0);
      expect(runner.run(), 1);
      expect(runner.appliedVersion, lfSchemaVersion);
      expect(runner.isUpToDate, isTrue);
      final ledger = db.select(
        'SELECT version, name, checksum FROM lf_schema_migrations',
      );
      expect(ledger, hasLength(1));
      expect(ledger.first['name'], 'local_first_baseline');
      expect((ledger.first['checksum']! as String).length, 64);
    });

    test('creates the 23 domain tables plus the migration ledger', () {
      final db = _open();
      MigrationRunner(db).run();
      final names = db
          .select(
            "SELECT name FROM sqlite_master WHERE type='table' AND name LIKE 'lf_%' AND name <> 'lf_schema_migrations'",
          )
          .map((r) => r['name']! as String)
          .toSet();
      expect(names, hasLength(23));
      expect(_count(db, 'lf_schema_migrations'), 1);
      expect(names, contains('lf_outbox'));
      expect(names, contains('lf_conflicts'));
      expect(names, contains('lf_journal_lines'));
      expect(names, contains('lf_stock_ledger'));
    });

    test('a second run is a no-op rather than a duplicate', () {
      final db = _open();
      final runner = MigrationRunner(db);
      runner.run();
      expect(runner.run(), 0);
      expect(_count(db, 'lf_schema_migrations'), 1);
    });

    test('rejects a migration edited after it applied', () {
      final db = _open();
      MigrationRunner(db).run();
      // Same version, different statements = the schema drifted.
      final tampered = <LfMigration>[
        LfMigration(
          version: 1,
          name: 'local_first_baseline',
          statements: [...lfSchemaV1, 'CREATE TABLE lf_sneaky (id TEXT)'],
        ),
      ];
      expect(
        () => MigrationRunner(db, migrations: tampered).run(),
        throwsA(isA<LfSchemaMismatch>()),
      );
    });

    test('refuses a two-direction journal line at the storage layer', () {
      final db = _open();
      MigrationRunner(db).run();
      db.execute(
        "INSERT INTO lf_journal_entries(id,company_id,entry_no,currency,updated_at_ms) VALUES('e1','c1','1','SAR',0)",
      );
      expect(
        () => db.execute(
          "INSERT INTO lf_journal_lines(id,entry_id,account_id,debit_minor,credit_minor) VALUES('l1','e1','a1',100,100)",
        ),
        throwsA(anything),
      );
      expect(
        () => db.execute(
          "INSERT INTO lf_journal_lines(id,entry_id,account_id,debit_minor,credit_minor) VALUES('l2','e1','a1',0,0)",
        ),
        throwsA(anything),
      );
      db.execute(
        "INSERT INTO lf_journal_lines(id,entry_id,account_id,debit_minor,credit_minor) VALUES('l3','e1','a1',100,0)",
      );
      expect(_count(db, 'lf_journal_lines'), 1);
    });

    test('refuses negative money anywhere it is stored', () {
      final db = _open();
      MigrationRunner(db).run();
      expect(
        () => db.execute(
          "INSERT INTO lf_receipts(id,customer_id,amount_minor,method,currency,received_at_ms,updated_at_ms) VALUES('r1','c1',-5,'cash','SAR',0,0)",
        ),
        throwsA(anything),
      );
    });
  });

  group('canonicalJson', () {
    test('key order does not change the hash', () {
      expect(
        requestHashOf({'b': 1, 'a': 2}),
        requestHashOf({'a': 2, 'b': 1}),
      );
    });

    test('a different value does change the hash', () {
      expect(requestHashOf({'a': 1}), isNot(requestHashOf({'a': 2})));
    });

    test('nested maps are normalised too', () {
      expect(
        requestHashOf({'x': {'z': 1, 'y': 2}}),
        requestHashOf({'x': {'y': 2, 'z': 1}}),
      );
    });

    test('a list order is meaningful and preserved', () {
      expect(requestHashOf([1, 2]), isNot(requestHashOf([2, 1])));
    });
  });

  group('OutboxStore', () {
    late CommonDatabase db;
    late OutboxStore store;

    setUp(() {
      db = _open();
      MigrationRunner(db).run();
      store = OutboxStore(db);
    });

    String enqueue({Map<String, dynamic>? payload, String? id}) => store.enqueue(
      entityType: 'order',
      entityId: 'ord_1',
      operation: 'create',
      payload: payload ?? {'total_minor': 1500},
      scopeKey: 'offline-v1:u1:c1:',
      operationId: id,
    );

    test('enqueues one pending row with a stable hash', () {
      final id = enqueue();
      final counts = store.counts();
      expect(counts[OutboxState.pending], 1);
      expect(counts.pendingWrites, 1);
      final row = db.select('SELECT * FROM lf_outbox WHERE operation_id=?', [id]).single;
      expect(row['payload_json'], '{"total_minor":1500}');
      expect(row['request_hash'], requestHashOf({'total_minor': 1500}));
      expect(row['attempts'], 0);
    });

    test('the same operation id with the same payload is a no-op', () {
      final first = enqueue(id: 'op_fixed');
      final second = enqueue(id: 'op_fixed');
      expect(first, second);
      expect(_count(db, 'lf_outbox'), 1);
    });

    test('the same id with a different payload is rejected loudly', () {
      enqueue(id: 'op_fixed');
      expect(
        () => enqueue(id: 'op_fixed', payload: {'total_minor': 9999}),
        throwsA(isA<StateError>()),
      );
      expect(_count(db, 'lf_outbox'), 1);
    });

    test('claims due work and hides it from a second claim', () {
      enqueue();
      enqueue(id: 'op_2');
      final first = store.claim(limit: 10);
      expect(first, hasLength(2));
      expect(first.first.state, OutboxState.inflight);
      expect(store.claim(limit: 10), isEmpty);
    });

    test('does not claim work whose retry is scheduled ahead', () {
      final base = DateTime.now().toUtc();
      final id = enqueue();
      // Same shape a failed send leaves behind: state pending, retry in 5 min.
      db.execute(
        'UPDATE lf_outbox SET next_attempt_at_ms=? WHERE operation_id=?',
        [base.add(const Duration(minutes: 5)).millisecondsSinceEpoch, id],
      );
      expect(store.claim(now: base.add(const Duration(minutes: 1))), isEmpty);
      expect(store.claim(now: base.add(const Duration(minutes: 6))), hasLength(1));
    });

    test('an expired lease is requeued without spending an attempt', () {
      enqueue();
      final start = DateTime.now().toUtc();
      store.claim(lease: const Duration(seconds: 30), now: start);
      expect(store.counts()[OutboxState.inflight], 1);
      final recovered = store.requeueExpiredLeases(
        now: start.add(const Duration(seconds: 31)),
      );
      expect(recovered, 1);
      expect(store.counts()[OutboxState.pending], 1);
      final row = db.select('SELECT attempts FROM lf_outbox').single;
      expect(row['attempts'], 0);
    });

    test('a live lease is not stolen', () {
      enqueue();
      final start = DateTime.now().toUtc();
      store.claim(lease: const Duration(seconds: 30), now: start);
      expect(
        store.requeueExpiredLeases(now: start.add(const Duration(seconds: 10))),
        0,
      );
    });

    test('failure increments attempts and sets a future retry', () {
      final id = enqueue();
      final now = DateTime.now().toUtc();
      final state = store.markFailed(
        id,
        error: 'timeout',
        backoff: const Duration(seconds: 4),
        now: now,
      );
      expect(state, OutboxState.failed);
      final row = db
          .select('SELECT attempts, next_attempt_at_ms, last_error FROM lf_outbox')
          .single;
      expect(row['attempts'], 1);
      expect(
        row['next_attempt_at_ms'],
        now.add(const Duration(seconds: 4)).millisecondsSinceEpoch,
      );
      expect(row['last_error'], 'timeout');
    });

    test('reaching maxAttempts moves the row to dead, not done', () {
      final id = enqueue();
      for (var i = 0; i < 5; i++) {
        store.markFailed(
          id,
          error: 'boom $i',
          backoff: Duration.zero,
          maxAttempts: 5,
        );
      }
      expect(store.counts()[OutboxState.dead], 1);
      expect(store.counts()[OutboxState.done], 0);
      expect(store.deadLetters(), hasLength(1));
      expect(store.counts().hasDeadLetters, isTrue);
    });

    test('a dead letter can be revived with a fresh budget', () {
      final id = enqueue();
      store.markFailed(id, error: 'x', backoff: Duration.zero, maxAttempts: 1);
      expect(store.counts()[OutboxState.dead], 1);
      store.revive(id);
      expect(store.counts()[OutboxState.pending], 1);
      final row = db.select('SELECT attempts FROM lf_outbox').single;
      expect(row['attempts'], 0);
    });

    test('backoff grows then caps at five minutes', () {
      expect(OutboxStore.backoffFor(0), const Duration(seconds: 2));
      expect(OutboxStore.backoffFor(1), const Duration(seconds: 4));
      expect(OutboxStore.backoffFor(3), const Duration(seconds: 16));
      expect(OutboxStore.backoffFor(8), const Duration(seconds: 300));
      expect(OutboxStore.backoffFor(60), const Duration(seconds: 300));
    });

    test('rejects an empty or control-character identifier', () {
      expect(
        () => store.enqueue(
          entityType: 'order',
          entityId: ' ',
          operation: 'create',
          payload: const {},
          scopeKey: 's',
        ),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => store.enqueue(
          entityType: 'ord\ner',
          entityId: 'x',
          operation: 'create',
          payload: const {},
          scopeKey: 's',
        ),
        throwsA(isA<ArgumentError>()),
      );
    });
  });

  registerAdditionalEngineGroups();
}

class _FakeTransport implements OutboxTransport {
  _FakeTransport(this._handler);

  final Future<OutboxSendResult> Function(OutboxEntry entry) _handler;

  @override
  Future<OutboxSendResult> send(OutboxEntry entry) => _handler(entry);
}

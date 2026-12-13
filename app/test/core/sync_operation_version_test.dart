// Purely technical outbox probes: no sales, stock, journal, receipt, provider,
// account balance, customer data, or production database is created or accessed.
import 'dart:convert';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/sync/sync_engine.dart';
import 'package:app/core/sync/sync_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

const probe = 'operation_version_probe';
void queue(LocalDatabase db, int version, {String? key, Object? payload}) {
  db.putAndQueueAtomic(
    entityType: probe,
    entityId: 'probe',
    version: version,
    payload: payload ?? {'probe': version},
    operationId: key ?? 'technical-version-$version',
    operation: 'upsert',
    requestHash: 'digest-$version',
    nowMs: 1,
  );
}

class VersionTransport implements SyncTransport {
  final sent = <int>[];
  @override
  Future<SyncPushResult> push({
    required String deviceId,
    required LocalSyncOperation operation,
  }) async {
    sent.add(operation.version);
    return SyncPushResult.applied(
      remote: SyncRemoteEntity(
        entityType: operation.entityType,
        entityId: operation.entityId,
        version: operation.version,
        payload: {'server_version': operation.version},
      ),
    );
  }

  @override
  Future<SyncPullResult> pull({
    required String deviceId,
    required String? cursor,
  }) async => const SyncPullResult(nextCursor: '0', entities: []);
}

void main() {
  test(
    'each queued operation keeps its own version after later local edits',
    () {
      final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      addTearDown(db.close);
      queue(db, 1);
      queue(db, 2);
      expect(db.entityRecord(probe, 'probe')?['version'], 2);
      expect(db.pendingSyncOperations().map((o) => o.version), [1, 2]);
      expect(db.localSchemaVersion, 2);
    },
  );
  test(
    'two queued technical commands are delivered in immutable version order',
    () async {
      final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      addTearDown(db.close);
      queue(db, 1);
      queue(db, 2);
      final transport = VersionTransport();
      final result = await SyncEngine(db, transport).runOnce();
      expect(transport.sent, [1, 2]);
      expect(result.pushed, 2);
      expect(
        jsonDecode(db.entityRecord(probe, 'probe')!['payload_json'] as String),
        {'server_version': 2},
      );
    },
  );
  test(
    'retrying the first command does not replace the second local projection',
    () {
      final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      addTearDown(db.close);
      queue(db, 1);
      queue(db, 2);
      queue(db, 1);
      expect(db.entityRecord(probe, 'probe')?['version'], 2);
      expect(
        jsonDecode(db.entityRecord(probe, 'probe')!['payload_json'] as String),
        {'probe': 2},
      );
      expect(db.pendingSyncOperations().map((o) => o.version), [1, 2]);
    },
  );
  test('identical caller hash cannot disguise changed payload on retry', () {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    queue(db, 1);
    expect(() => queue(db, 1, payload: {'probe': 'changed'}), throwsStateError);
    expect(
      jsonDecode(
        db.syncOperation('technical-version-1')!['payload_json'] as String,
      ),
      {'probe': 1},
    );
  });
  test(
    'equivalent map key order is an idempotent retry, not a new version',
    () {
      final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      addTearDown(db.close);
      queue(db, 1, payload: {'a': 1, 'b': 2});
      queue(db, 1, payload: {'b': 2, 'a': 1});
      expect(db.pendingSyncCount(), 1);
      expect(db.pendingSyncOperations().single.version, 1);
    },
  );
  test('public entity writes cannot replace reserved version evidence', () {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    queue(db, 1);
    expect(
      () => LocalEntityStore(db).put(
        type: 'sync_operation_evidence',
        id: 'technical-version-1',
        payload: {'fake': true},
      ),
      throwsStateError,
    );
    expect(
      () => LocalEntityStore(db).putAndQueue(
        type: 'sync_operation_evidence',
        id: 'fake',
        payload: {'fake': true},
        operationId: 'fake-evidence-operation',
        requestHash: 'fake',
      ),
      throwsStateError,
    );
    expect(db.pendingSyncOperations().single.version, 1);
  });
  test('remote projection cannot supply operation version evidence', () {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    expect(
      () => db.applyRemoteEntity(
        entityType: 'sync_operation_evidence',
        entityId: 'fake',
        version: 1,
        payload: {'fake': true},
      ),
      throwsStateError,
    );
    expect(db.entityRecord('sync_operation_evidence', 'fake'), isNull);
  });
  test(
    'legacy queue without evidence is held even if latest entity has a version',
    () async {
      final raw = sqlite3.openInMemory();
      final db = LocalDatabase.inMemoryForTest(raw);
      addTearDown(db.close);
      queue(db, 1);
      raw.execute('DELETE FROM entity_records WHERE entity_type=?', [
        'sync_operation_evidence',
      ]);
      db.upsertEntityRecord(
        entityType: probe,
        entityId: 'probe',
        version: 99,
        payload: {'latest': 'not-command-version'},
      );
      expect(db.pendingSyncOperations().single.version, 0);
      final transport = VersionTransport();
      final result = await SyncEngine(db, transport).runOnce();
      expect(transport.sent, isEmpty);
      expect(result.conflicts, 1);
      expect(
        db.syncOperation('technical-version-1')?['status'],
        SyncOperationStatus.conflict,
      );
      expect(
        db.syncConflict('operation-evidence:technical-version-1')?['reason'],
        'sync_operation_version_evidence_required',
      );
    },
  );
  test(
    'tampered queued payload fails closed instead of borrowing latest version',
    () async {
      final raw = sqlite3.openInMemory();
      final db = LocalDatabase.inMemoryForTest(raw);
      addTearDown(db.close);
      queue(db, 1);
      raw.execute(
        'UPDATE sync_operations SET payload_json=? WHERE operation_id=?',
        [
          jsonEncode({'tampered': true}),
          'technical-version-1',
        ],
      );
      final transport = VersionTransport();
      final result = await SyncEngine(db, transport).runOnce();
      expect(transport.sent, isEmpty);
      expect(result.conflicts, 1);
      expect(db.claimGenericSyncSend('technical-version-1'), false);
    },
  );
  test('failed enqueue rolls back projection and evidence together', () {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    queue(db, 1);
    final before = db.entityRecord(probe, 'probe')!['payload_json'];
    expect(() => queue(db, 1, key: 'nonadvancing-operation'), throwsStateError);
    expect(db.entityRecord(probe, 'probe')!['payload_json'], before);
    expect(db.syncOperation('nonadvancing-operation'), isNull);
    expect(
      db.entityRecord('sync_operation_evidence', 'nonadvancing-operation'),
      isNull,
    );
  });
  test(
    'JSON technical backup preserves evidence and leaves reconnect quarantined',
    () {
      final source = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      addTearDown(source.close);
      queue(source, 1);
      queue(source, 2);
      final document = jsonDecode(
        jsonEncode(source.createLocalBackupDocument()),
      );
      final target = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      addTearDown(target.close);
      target.restoreLocalBackupDocument(document);
      expect(target.pendingSyncOperations().map((o) => o.version), [1, 2]);
      expect(target.requiresRestoreReview, true);
      expect(
        () => target.setSyncMetadata('restore_review_required', 'no'),
        throwsStateError,
      );
    },
  );
  test('SQLite technical snapshot restores evidence without changing schema validation', () async {
    // Match production native URI support for VACUUM and the named in-memory VFS.
    final source = LocalDatabase.inMemoryForTest(
      sqlite3.open(':memory:', uri: true),
    );
    addTearDown(source.close);
    queue(source, 1);
    queue(source, 2);
    final lease = source.beginMaintenance();
    final bytes = await source.runMaintenanceWork(
      lease,
      () async => source.createSqliteBusinessSnapshot(),
    );
    source.endMaintenance(lease);
    final target = LocalDatabase.inMemoryForTest(
      sqlite3.open(':memory:', uri: true),
    );
    addTearDown(target.close);
    final restoreLease = target.beginMaintenance();
    try {
      await target.runMaintenanceWork(restoreLease, () async {
        target.inspectSqliteBusinessSnapshot(bytes);
        target.restoreSqliteBusinessSnapshot(bytes);
      });
    } finally {
      target.endMaintenance(restoreLease);
    }
    expect(target.pendingSyncOperations().map((o) => o.version), [1, 2]);
    expect(target.requiresRestoreReview, true);
    expect((await SyncEngine(target, VersionTransport()).runOnce()).pushed, 0);
  });
  test('version classifier leaves canonical envelopes unchanged but pins generic events', () {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    expect(db.usesCanonicalSyncVersion('address', const {}), true);
    expect(db.usesCanonicalSyncVersion('cart_line', const {}), true);
    expect(
      db.usesCanonicalSyncVersion('order', const {'_commerce_command': {}}),
      true,
    );
    expect(
      db.usesCanonicalSyncVersion('order', const {
        'sync_action': 'order_status',
      }),
      false,
    );
    expect(
      db.usesCanonicalSyncVersion('order', const {
        'sync_action': 'shipment_status',
      }),
      false,
    );
    expect(
      db.usesCanonicalSyncVersion('order', const {
        'sync_action': 'customer_receipt',
      }),
      false,
    );
  });
  test(
    'exhausted technical operation keeps its local projection until review',
    () async {
      final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      addTearDown(db.close);
      queue(db, 1);
      db.markSyncRetry(
        'technical-version-1',
        error: 'technical-limit',
        failureClass: SyncFailureClass.transient,
        nextAttemptAtMs: 1,
        deadLetter: true,
      );
      expect(db.hasOutstandingSyncOperation(probe, 'probe'), true);
      LocalEntityStore(db).put(
        type: probe,
        id: 'probe',
        payload: {'network_cache': 'must-not-replace-local'},
      );
      expect(
        jsonDecode(db.entityRecord(probe, 'probe')!['payload_json'] as String),
        {'probe': 1},
      );
      final result = await SyncEngine(db, VersionTransport()).runOnce();
      expect(result.pushed, 0);
    },
  );
  test('a later version waits while an earlier send is backed off', () async {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    queue(db, 1);
    queue(db, 2);
    db.markSyncRetry(
      'technical-version-1',
      error: 'technical-offline',
      failureClass: SyncFailureClass.transient,
      nextAttemptAtMs: DateTime.now().millisecondsSinceEpoch + 60000,
    );
    final transport = VersionTransport();
    expect(db.claimGenericSyncSend('technical-version-2'), false);
    expect((await SyncEngine(db, transport).runOnce()).pushed, 0);
    expect(transport.sent, isEmpty);
    expect(db.syncOperation('technical-version-2')?['attempts'], 0);
    db.markSyncResult(
      'technical-version-1',
      status: SyncOperationStatus.applied,
    );
    expect((await SyncEngine(db, transport).runOnce()).pushed, 1);
    expect(transport.sent, [2]);
  });
  test('clock rollback cannot reverse durable insertion order', () {
    final raw = sqlite3.openInMemory();
    final db = LocalDatabase.inMemoryForTest(raw);
    addTearDown(db.close);
    queue(db, 1);
    queue(db, 2);
    raw.execute(
      'UPDATE sync_operations SET created_at_ms=1000 WHERE operation_id=?',
      ['technical-version-1'],
    );
    raw.execute(
      'UPDATE sync_operations SET created_at_ms=1 WHERE operation_id=?',
      ['technical-version-2'],
    );
    expect(db.pendingSyncOperations().map((o) => o.version), [1, 2]);
  });
}

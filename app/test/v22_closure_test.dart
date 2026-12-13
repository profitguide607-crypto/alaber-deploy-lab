import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/sync/sync_engine.dart';
import 'package:app/core/sync/sync_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

/// A transport that is genuinely unreachable until `online` flips.
class OfflineTransport implements SyncTransport {
  OfflineTransport({this.conflictOn});
  bool online = false;
  final String? conflictOn;
  int applied = 0;
  @override
  Future<SyncPushResult> push({
    required String deviceId,
    required LocalSyncOperation operation,
  }) async {
    if (!online) throw StateError('network_down');
    if (conflictOn == operation.entityId) {
      const remote = SyncRemoteEntity(
        entityType: 'catalog',
        entityId: 'p-x',
        version: 9,
        payload: {'id': 'p-x', 'name': 'server'},
      );
      return const SyncPushResult.conflicted(remote: remote, conflict: remote);
    }
    applied++;
    return const SyncPushResult.applied();
  }

  @override
  Future<SyncPullResult> pull({
    required String deviceId,
    required String? cursor,
  }) async {
    if (!online) throw StateError('network_down');
    return SyncPullResult(nextCursor: cursor ?? 'c1', entities: const []);
  }
}

void main() {
  test('offline edits survive a restart and drain exactly once when back online', () async {
    final path = './.dart_tool/v22_offline_closure.db';
    final clean = sqlite3.open(path);
    clean.execute('DROP TABLE IF EXISTS entity_records');
    clean.execute('DROP TABLE IF EXISTS sync_operations');
    clean.execute('DROP TABLE IF EXISTS sync_conflicts');
    clean.execute('DROP TABLE IF EXISTS local_schema_meta');
    clean.execute('DROP TABLE IF EXISTS local_entity_registry');
    clean.execute('DROP TABLE IF EXISTS local_outbox');
    clean.close();
    final transport = OfflineTransport();

    var db = LocalDatabase.inMemoryForTest(sqlite3.open(path));
    var store = LocalEntityStore(db);
    store.putAndQueue(type: 'catalog', id: 'p-1', payload: {'id': 'p-1', 'name': 'offline-1'}, operationId: 'op-a', requestHash: 'h1');
    store.putAndQueue(type: 'catalog', id: 'p-2', payload: {'id': 'p-2', 'name': 'offline-2'}, operationId: 'op-b', requestHash: 'h2');
    final offlineRun = await SyncEngine(db, transport).runOnce();
    expect(offlineRun.pushed, 0, reason: 'nothing may be acknowledged while the network is down');
    final queuedBeforeRestart = db.pendingSyncCount();
    expect(queuedBeforeRestart, greaterThanOrEqualTo(2));
    db.close();

    db = LocalDatabase.inMemoryForTest(sqlite3.open(path));
    store = LocalEntityStore(db);
    expect(db.pendingSyncCount(), queuedBeforeRestart, reason: 'the outbox must survive a process restart');
    final queued = db.pendingSyncOperations(limit: 10)
        .map((operation) => '${operation.entityId}:${operation.requestHash}')
        .toList();
    expect(queued, contains('p-1:h1'), reason: 'the queued edit must reference the exact entity after restart');
    expect(queued, contains('p-2:h2'));

    transport.online = true;
    final onlineRun = await SyncEngine(db, transport).runOnce();
    expect(onlineRun.pushed, queuedBeforeRestart);
    expect(transport.applied, queuedBeforeRestart);
    expect(db.pendingSyncCount(), 0);
    final repeatRun = await SyncEngine(db, transport).runOnce();
    expect(repeatRun.pushed, 0, reason: 'a drained outbox must not deliver twice');
    expect(transport.applied, queuedBeforeRestart);
    db.close();
  });

  test('a server version conflict is counted as a conflict and not retried as success', () async {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    LocalEntityStore(db).putAndQueue(type: 'catalog', id: 'p-x', payload: {'id': 'p-x', 'name': 'local'}, operationId: 'op-c', requestHash: 'h3');
    final transport = OfflineTransport(conflictOn: 'p-x')..online = true;
    final result = await SyncEngine(db, transport).runOnce();
    expect(result.conflicts, 1);
    expect(result.pushed, 0);
    expect(transport.applied, 0, reason: 'a conflicted write must never be reported as applied');
    expect(db.pendingSyncCount(), 0, reason: 'the conflicted operation leaves the retry queue for review');
  });
}

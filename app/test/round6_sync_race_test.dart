import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/sync/sync_engine.dart';
import 'package:app/core/sync/sync_models.dart';
import 'package:app/core/sync/sync_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class _Race implements SyncTransport {
  final started = Completer<void>();
  final response = Completer<SyncPushResult>();
  @override
  Future<SyncPushResult> push({
    required String deviceId,
    required LocalSyncOperation operation,
  }) {
    if (!started.isCompleted) {
      started.complete();
    }
    return response.future;
  }

  @override
  Future<SyncPullResult> pull({
    required String deviceId,
    required String? cursor,
  }) async => const SyncPullResult(entities: [], nextCursor: null);
}

void main() {
  test('old acknowledgement cannot overwrite a newer edit made during network request', () async {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    final store = LocalEntityStore(db);
    store.putAndQueue(
      type: 'catalog',
      id: 'p',
      payload: {'id': 'p', 'name': 'first'},
      operationId: 'first',
      requestHash: 'first',
    );
    final t = _Race();
    final run = SyncEngine(db, t).runOnce();
    await t.started.future;
    store.putAndQueue(
      type: 'catalog',
      id: 'p',
      payload: {'id': 'p', 'name': 'newest'},
      operationId: 'second',
      requestHash: 'second',
      operation: 'update',
    );
    t.response.complete(
      const SyncPushResult.applied(
        remote: SyncRemoteEntity(
          entityType: 'catalog',
          entityId: 'p',
          version: 1,
          payload: {'id': 'p', 'name': 'old-server-response'},
        ),
      ),
    );
    final result = await run;
    expect(result.pushed, 1);
    expect(store.get('catalog', 'p')!['name'], 'newest');
    expect(db.pendingSyncOperations().single.id, 'second');
  });
  test('runtime finishing after provider disposal does not notify disposed listeners', () async {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    LocalEntityStore(db).putAndQueue(
      type: 'catalog',
      id: 'p',
      payload: {'id': 'p'},
      operationId: 'first',
      requestHash: 'first',
    );
    final t = _Race();
    final runtime = SyncRuntime(
      AsyncData(SyncEngine(db, t)),
      signedIn: true,
      networkAllowed: true,
      wifiOnly: false,
    );
    final run = runtime.runNow();
    await t.started.future;
    runtime.dispose();
    t.response.complete(const SyncPushResult.applied());
    expect((await run)?.pushed, 1);
  });
}

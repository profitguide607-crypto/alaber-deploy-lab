import 'dart:async';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/sync/sync_engine.dart';
import 'package:app/core/sync/sync_models.dart';
import 'package:app/core/sync/sync_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

class _GatedTransport implements SyncTransport {
  final started = Completer<void>();
  final release = Completer<void>();

  @override
  Future<SyncPushResult> push({
    required String deviceId,
    required LocalSyncOperation operation,
  }) async {
    if (!started.isCompleted) started.complete();
    await release.future;
    return const SyncPushResult.applied();
  }

  @override
  Future<SyncPullResult> pull({
    required String deviceId,
    required String? cursor,
  }) async => SyncPullResult(nextCursor: cursor, entities: const []);
}

void main() {
  test('publishes running state before work and clears it on completion', () async {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(database.close);
    LocalEntityStore(database).putAndQueue(
      type: 'catalog',
      id: 'product-1',
      payload: const {'id': 'product-1'},
      operationId: 'operation-1',
      requestHash: 'request-1',
    );
    final transport = _GatedTransport();
    final runtime = SyncRuntime(
      AsyncData(SyncEngine(database, transport)),
      signedIn: true,
      networkAllowed: true,
      wifiOnly: false,
    );
    addTearDown(runtime.dispose);

    final observedStates = <bool>[];
    runtime.addListener(() => observedStates.add(runtime.isRunning));
    final run = runtime.runNow();

    expect(runtime.isRunning, isTrue);
    await transport.started.future;
    expect(runtime.isRunning, isTrue);
    transport.release.complete();
    await run;

    expect(runtime.isRunning, isFalse);
    expect(observedStates, contains(true));
    expect(observedStates.last, isFalse);
  });
}

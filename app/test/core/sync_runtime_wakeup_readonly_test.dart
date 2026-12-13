import 'dart:async';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/sync/sync_engine.dart';
import 'package:app/core/sync/sync_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

// Empty schema and scheduler metadata only. No entities, business rows or network.
class _DatabaseProbe extends LocalDatabase {
  _DatabaseProbe() : super(sqlite3.openInMemory());
  int pending = 0;
  void changed() => setAppSetting('scheduler_probe', '${businessRevision + 1}');
  @override
  int pendingSyncCount() => pending;
}

_DatabaseProbe _database() {
  final db = _DatabaseProbe();
  addTearDown(db.close);
  return db;
}

class _EngineProbe implements SyncEngine {
  _EngineProbe(this.database);
  @override
  final _DatabaseProbe database;
  int calls = 0;
  Completer<SyncRunResult>? gate;
  SyncRunResult result = const SyncRunResult(
    pushed: 0,
    pulled: 0,
    conflicts: 0,
    failed: 0,
  );
  @override
  Future<SyncRunResult> runOnce({
    int batchSize = 50,
    String? operationId,
  }) async {
    calls++;
    return gate == null ? result : gate!.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('No transport in a read-only scheduler test');
}

SyncRuntime _runtime(
  _EngineProbe engine, {
  bool allowed = true,
  void Function()? settled,
}) => SyncRuntime(
  AsyncData(engine),
  signedIn: true,
  networkAllowed: allowed,
  wifiOnly: false,
  onSettled: settled,
);

void main() {
  test(
    'pull-only changes invalidate views and partial failure is not success',
    () async {
      final engine = _EngineProbe(_database())
        ..result = const SyncRunResult(
          pushed: 0,
          pulled: 1,
          conflicts: 0,
          failed: 0,
        );
      var settled = 0;
      final runtime = _runtime(engine, settled: () => settled++);
      addTearDown(runtime.dispose);
      await runtime.runNow();
      expect(settled, 1);
      engine.result = const SyncRunResult(
        pushed: 0,
        pulled: 0,
        conflicts: 0,
        failed: 1,
      );
      await runtime.runNow();
      expect(runtime.lastError, 'sync_retry_pending');
      expect(settled, 1);
    },
  );

  testWidgets(
    'queued revision wakes existing engine without duplicate timers',
    (tester) async {
      final db = _database();
      final engine = _EngineProbe(db);
      final runtime = _runtime(engine);
      runtime.start();
      runtime.start();
      await tester.pump(const Duration(milliseconds: 300));
      expect(engine.calls, 1);
      db.changed();
      db.pending = 1;
      await tester.pump(const Duration(seconds: 1));
      expect(engine.calls, 2);
      await tester.pump(const Duration(seconds: 2));
      expect(engine.calls, 2);
      runtime.dispose();
      await tester.pump(const Duration(seconds: 31));
      expect(engine.calls, 2);
    },
  );

  testWidgets('maintenance and restore review block wake-ups', (tester) async {
    final db = _database();
    final lease = db.beginMaintenance();
    final engine = _EngineProbe(db);
    final runtime = _runtime(engine);
    runtime.start();
    db.pending = 1;
    await tester.pump(const Duration(seconds: 2));
    expect(engine.calls, 0);
    db.endMaintenance(lease);
    db.setSyncMetadata('restore_review_required', 'yes');
    await tester.pump(const Duration(seconds: 1));
    expect(engine.calls, 0);
    expect(db.requiresRestoreReview, isTrue);
    runtime.dispose();
  });

  test('closed database prevents a scheduled run', () async {
    final db = _database()..pending = 1;
    final engine = _EngineProbe(db);
    final runtime = _runtime(engine);
    db.close();
    await runtime.runNow();
    expect(engine.calls, 0);
    runtime.dispose();
  });

  testWidgets('offline gate creates no timer or transport traffic', (
    tester,
  ) async {
    final engine = _EngineProbe(_database()..pending = 1);
    final runtime = _runtime(engine, allowed: false);
    runtime.start();
    await tester.pump(const Duration(seconds: 31));
    await runtime.runNow();
    expect(engine.calls, 0);
    runtime.dispose();
  });

  testWidgets('concurrent wake-ups coalesce into the same in-flight run', (
    tester,
  ) async {
    final engine = _EngineProbe(_database())..gate = Completer<SyncRunResult>();
    final runtime = _runtime(engine);
    final first = runtime.runNow();
    final second = runtime.runNow();
    expect(identical(first, second), isTrue);
    await tester.pump();
    expect(engine.calls, 1);
    engine.gate!.complete(engine.result);
    await first;
    runtime.dispose();
  });
}

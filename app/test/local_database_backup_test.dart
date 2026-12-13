import 'package:app/core/database/local_database.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('restore replaces business state atomically but preserves local identity', () {
    final source = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    final target = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(source.close);
    addTearDown(target.close);

    source.setSyncMetadata('device_id', 'source-device');
    source.setSyncMetadata('local_workspace_import_v1', 'complete');
    source.upsertEntityRecord(
      entityType: 'order',
      entityId: 'order-1',
      version: 1,
      payload: const {'id': 'order-1', 'totalMinor': 2500},
    );
    source.upsertEntityRecord(
      entityType: 'session_user',
      entityId: 'source-user',
      version: 1,
      payload: const {'id': 'source-user'},
    );
    source.enqueueSyncOperation(
      operationId: 'op-1',
      entityType: 'order',
      entityId: 'order-1',
      operation: 'create',
      payload: const {'id': 'order-1'},
      requestHash: 'order-hash',
    );
    source.markSyncSending('op-1');

    target.setSyncMetadata('device_id', 'target-device');
    target.setSyncMetadata('server_cursor', 'old-cursor');
    target.setSyncMetadata('local_workspace_import_v1', 'complete');
    target.setAppSetting('active_local_user_id', 'target-user');
    target.upsertEntityRecord(
      entityType: 'session_user',
      entityId: 'target-user',
      version: 1,
      payload: const {'id': 'target-user'},
    );
    target.upsertEntityRecord(
      entityType: 'product',
      entityId: 'old-product',
      version: 1,
      payload: const {'id': 'old-product'},
    );

    final backup = source.createLocalBackupDocument();
    expect(target.inspectLocalBackupDocument(backup)['entity_records'], 1);
    target.restoreLocalBackupDocument(backup);

    expect(target.entityRecord('order', 'order-1'), isNotNull);
    expect(target.entityRecord('product', 'old-product'), isNull);
    expect(target.entityRecord('session_user', 'source-user'), isNull);
    expect(target.entityRecord('session_user', 'target-user'), isNotNull);
    expect(target.appSetting('active_local_user_id'), 'target-user');
    expect(target.syncMetadata('device_id'), 'target-device');
    expect(target.syncMetadata('server_cursor'), isNull);
    expect(target.syncMetadata('local_workspace_import_v1'), 'complete');
    expect(target.pendingSyncOperations().single.status, 'pending');
  });

  test('invalid backup is rejected before any current state changes', () {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(database.close);
    database.upsertEntityRecord(
      entityType: 'product',
      entityId: 'keep-me',
      version: 1,
      payload: const {'id': 'keep-me'},
    );

    expect(
      () => database.restoreLocalBackupDocument({'format': 'wrong'}),
      throwsA(isA<FormatException>()),
    );
    expect(database.entityRecord('product', 'keep-me'), isNotNull);
  });
}

// Technical protocol regression tests only: no sales, inventory, journals,
// receipts, provider API, production database, or business seed data.
import 'dart:convert';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/sync/dio_sync_transport.dart';
import 'package:app/core/sync/sync_engine.dart';
import 'package:app/core/sync/sync_models.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

const probeType = 'sync_protocol_probe';
LocalSyncOperation op() => LocalSyncOperation(
  id: 'technical-probe-0001',
  entityType: probeType,
  entityId: 'probe-1',
  operation: 'upsert',
  payloadJson: jsonEncode({'probe': 'local'}),
  version: 1,
  requestHash: 'technical-probe-fingerprint',
  status: 'pending',
  attempts: 0,
  createdAtMs: 1,
  updatedAtMs: 1,
);
SyncRemoteEntity remote(String id, int version, {String value = 'remote'}) =>
    SyncRemoteEntity(
      entityType: probeType,
      entityId: id,
      version: version,
      payload: {'probe': value},
    );
Dio mockDio(Map<String, dynamic> body) {
  final dio = Dio(BaseOptions(baseUrl: 'https://example.invalid/v1'));
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) => handler.resolve(
        Response(requestOptions: options, statusCode: 200, data: body),
      ),
    ),
  );
  return dio;
}

Map<String, dynamic> accepted() => {
  'accepted': [
    {
      'operationId': op().id,
      'status': 'accepted',
      'applied': true,
      'entityType': probeType,
      'entityId': 'probe-1',
      'version': 1,
      'result': {'probe': 'server'},
    },
  ],
  'conflicts': [],
};

class ProbeTransport implements SyncTransport {
  ProbeTransport({
    this.pushReply = const SyncPushResult.applied(),
    this.entities = const [],
    this.onPush,
  });
  final SyncPushResult pushReply;
  final List<SyncRemoteEntity> entities;
  final void Function()? onPush;
  @override
  Future<SyncPushResult> push({
    required String deviceId,
    required LocalSyncOperation operation,
  }) async {
    onPush?.call();
    return pushReply;
  }

  @override
  Future<SyncPullResult> pull({
    required String deviceId,
    required String? cursor,
  }) async => SyncPullResult(nextCursor: '7', entities: entities);
}

void queueProbe(LocalDatabase db) => LocalEntityStore(db).putAndQueue(
  type: probeType,
  id: 'probe-1',
  payload: {'probe': 'local'},
  operationId: op().id,
  requestHash: op().requestHash,
);

void main() {
  test('wire acceptance requires exact operation identity and authoritative result', () async {
    final dio = mockDio(accepted());
    addTearDown(() => dio.close(force: true));
    final result = await DioSyncTransport(dio)
        .push(deviceId: 'technical-device', operation: op());
    expect(result.status, SyncOperationStatus.applied);
    expect(result.remote?.payload, {'probe': 'server'});
  });
  for (final field in [
    'operationId',
    'entityId',
    'entityType',
    'version',
    'result',
  ]) {
    test(
      'malformed $field acknowledgement remains reviewable instead of applied',
      () async {
        final body = accepted();
        final row = (body['accepted'] as List).single as Map;
        if (field == 'result') {
          row.remove(field);
        } else {
          row[field] = field == 'version' ? 2 : 'wrong-identity';
        }
        final dio = mockDio(body);
        addTearDown(() => dio.close(force: true));
        final result = await DioSyncTransport(dio)
            .push(deviceId: 'technical-device', operation: op());
        expect(result.status, SyncOperationStatus.conflict);
        expect(result.remote?.payload['review_required'], true);
      },
    );
  }
  test('wrapped conflict retains actual remote payload and version', () async {
    final dio = mockDio({
      'accepted': [],
      'conflicts': [
        {
          'operationId': op().id,
          'status': 'conflict',
          'entityType': probeType,
          'entityId': 'probe-1',
          'remoteVersion': 4,
          'remote': {
            'entityType': probeType,
            'entityId': 'probe-1',
            'version': 4,
            'payload': {'probe': 'conflict-evidence'},
            'deleted': false,
          },
        },
      ],
    });
    addTearDown(() => dio.close(force: true));
    final result = await DioSyncTransport(dio)
        .push(deviceId: 'technical-device', operation: op());
    expect(result.conflict?.version, 4);
    expect(result.conflict?.payload['probe'], 'conflict-evidence');
  });
  test(
    'malformed pulled item is rejected, not silently filtered out',
    () async {
      final dio = mockDio({
        'cursor': '3',
        'entities': [false],
      });
      addTearDown(() => dio.close(force: true));
      await expectLater(
        DioSyncTransport(dio).pull(deviceId: 'technical-device', cursor: '0'),
        throwsFormatException,
      );
    },
  );
  test('regressing pull cursor is rejected', () async {
    final dio = mockDio({'cursor': '2', 'entities': []});
    addTearDown(() => dio.close(force: true));
    await expectLater(
      DioSyncTransport(dio).pull(deviceId: 'technical-device', cursor: '3'),
      throwsFormatException,
    );
  });
  test('page rollback preserves old cursor and removes partially applied technical entity', () async {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    db.setSyncMetadata('sync_cursor', '0');
    final result = await SyncEngine(
      db,
      ProbeTransport(
        entities: [remote('probe-valid', 1), remote('probe-bad', -1)],
      ),
    ).runOnce();
    expect(result.failed, 1);
    expect(result.pulled, 0);
    expect(db.entityRecord(probeType, 'probe-valid'), isNull);
    expect(db.syncMetadata('sync_cursor'), '0');
  });
  test(
    'mismatched custom acknowledgement does not overwrite another entity',
    () async {
      final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      addTearDown(db.close);
      queueProbe(db);
      final result = await SyncEngine(
        db,
        ProbeTransport(
          pushReply: SyncPushResult.applied(remote: remote('wrong-probe', 1)),
        ),
      ).runOnce();
      expect(result.pushed, 0);
      expect(result.conflicts, 1);
      expect(
        db.syncOperation(op().id)?['status'],
        SyncOperationStatus.conflict,
      );
      expect(db.entityRecord(probeType, 'wrong-probe'), isNull);
      expect(db.syncConflict('ack:${op().id}'), isNotNull);
    },
  );
  test(
    'an acknowledgement never replaces a newer local generic entity',
    () async {
      final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      addTearDown(db.close);
      queueProbe(db);
      final result = await SyncEngine(
        db,
        ProbeTransport(
          onPush: () => db.upsertEntityRecord(
            entityType: probeType,
            entityId: 'probe-1',
            version: 2,
            payload: {'probe': 'newer-local'},
          ),
          pushReply: SyncPushResult.applied(remote: remote('probe-1', 1)),
        ),
      ).runOnce();
      expect(result.pushed, 1);
      expect(db.entityRecord(probeType, 'probe-1')?['version'], 2);
      expect(
        db.entityRecord(probeType, 'probe-1')?['payload_json'],
        contains('newer-local'),
      );
    },
  );
  test('pending local operation keeps remote conflict evidence and cursor together', () async {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    queueProbe(db);
    final result = await SyncEngine(
      db,
      ProbeTransport(entities: [remote('probe-1', 3)]),
      canPushOperation: (_) => false,
    ).runOnce();
    expect(result.conflicts, 1);
    expect(result.pulled, 0);
    expect(db.syncConflict('pull:$probeType:probe-1:3'), isNotNull);
    expect(db.syncMetadata('sync_cursor'), '7');
    expect(
      db.entityRecord(probeType, 'probe-1')?['payload_json'],
      contains('local'),
    );
  });
  test(
    'replayed equal technical pull page is not counted as a second write',
    () async {
      final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      addTearDown(db.close);
      final engine = SyncEngine(
        db,
        ProbeTransport(entities: [remote('probe-1', 1)]),
      );
      expect((await engine.runOnce()).pulled, 1);
      expect((await engine.runOnce()).pulled, 0);
      expect(db.entityRecord(probeType, 'probe-1')?['version'], 1);
    },
  );
  test('only one generic sender claims a pending technical operation', () {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    queueProbe(db);
    expect(db.claimGenericSyncSend(op().id), true);
    expect(db.claimGenericSyncSend(op().id), false);
    expect(db.syncOperation(op().id)?['attempts'], 1);
  });
  test('an unresolved conflict prevents a generic send claim', () {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    queueProbe(db);
    db.recordSyncConflict(
      conflictId: 'technical-conflict',
      operationId: op().id,
      entityType: probeType,
      entityId: 'probe-1',
      local: {'probe': 'local'},
      remote: {'probe': 'remote'},
      reason: 'technical_probe',
    );
    expect(db.claimGenericSyncSend(op().id), false);
    expect(db.syncOperation(op().id)?['attempts'], 0);
  });
  test(
    'the fifth failed send is held without a sixth automatic attempt',
    () async {
      final raw = sqlite3.openInMemory();
      final db = LocalDatabase.inMemoryForTest(raw);
      addTearDown(db.close);
      queueProbe(db);
      raw.execute(
        'UPDATE sync_operations SET attempts=4 WHERE operation_id=?',
        [op().id],
      );
      final result = await SyncEngine(
        db,
        ProbeTransport(
          pushReply: const SyncPushResult.failed('technical-offline'),
        ),
      ).runOnce();
      expect(result.failed, 1);
      expect(db.syncOperation(op().id)?['attempts'], 5);
      expect(
        db.syncOperation(op().id)?['status'],
        SyncOperationStatus.deadLetter,
      );
      expect(db.pendingSyncOperations(), isEmpty);
    },
  );
}

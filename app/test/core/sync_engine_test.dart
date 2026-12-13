import 'dart:convert';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/sync/dio_sync_transport.dart';
import 'package:app/core/sync/sync_engine.dart';
import 'package:app/core/sync/sync_models.dart';
import 'package:dio/dio.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeTransport implements SyncTransport {
  FakeTransport({this.pushResult = const SyncPushResult.applied(), this.failPull = false});
  final SyncPushResult pushResult;
  final bool failPull;
  int pushes = 0;
  @override
  Future<SyncPushResult> push({required String deviceId, required LocalSyncOperation operation}) async {
    pushes++;
    return pushResult;
  }
  @override
  Future<SyncPullResult> pull({required String deviceId, required String? cursor}) async {
    if (failPull) throw StateError('offline');
    return SyncPullResult(nextCursor: 'cursor-1', entities: [
      const SyncRemoteEntity(entityType: 'catalog', entityId: 'p-1', version: 2, payload: {'id': 'p-1', 'name': 'remote'}),
    ]);
  }
}

void main() {
  test('pushes outbox once and applies pull cursor', () async {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    LocalEntityStore(db).putAndQueue(type: 'catalog', id: 'p-2', payload: {'id': 'p-2'}, operationId: 'op-1', requestHash: 'hash');
    final transport = FakeTransport();
    final result = await SyncEngine(db, transport).runOnce();
    expect(result.pushed, 1);
    expect(result.pulled, 1);
    expect(transport.pushes, 1);
    expect(db.syncMetadata('sync_cursor'), 'cursor-1');
    expect(db.entityRecord('catalog', 'p-1'), isNotNull);
    expect(db.pendingSyncCount(), 0);
  });

  test('does not overwrite an entity with a pending local operation', () async {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    LocalEntityStore(db).putAndQueue(type: 'catalog', id: 'p-1', payload: {'name': 'local'}, operationId: 'op-2', requestHash: 'hash');
    final result = await SyncEngine(
      db,
      FakeTransport(pushResult: const SyncPushResult.failed('offline')),
    ).runOnce();
    expect(result.conflicts, 1);
    expect(db.entityRecord('catalog', 'p-1')?['payload_json'], contains('local'));
  });

  test('keeps the local cursor and returns a result when pull is unavailable', () async {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    final result = await SyncEngine(
      db,
      FakeTransport(failPull: true),
    ).runOnce();
    expect(result.failed, 1);
    expect(db.syncMetadata('sync_cursor'), isNull);
  });

  test('does not replace an equal local version with a different remote payload', () async {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    LocalEntityStore(db).put(
      type: 'catalog',
      id: 'p-1',
      version: 2,
      payload: {'id': 'p-1', 'name': 'local'},
    );
    await SyncEngine(db, FakeTransport()).runOnce();
    expect(db.entityRecord('catalog', 'p-1')?['payload_json'], contains('local'));
  });

  test('starts a new outbox entity at version 1 and increments on update', () {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    final store = LocalEntityStore(db);

    store.putAndQueue(
      type: 'catalog',
      id: 'p-1',
      payload: {'id': 'p-1', 'name': 'first'},
      operationId: 'op-create',
      requestHash: 'create',
    );
    expect(db.entityRecord('catalog', 'p-1')?['version'], 1);
    expect(db.pendingSyncOperations().single.version, 1);

    db.markSyncResult('op-create', status: SyncOperationStatus.applied);
    store.putAndQueue(
      type: 'catalog',
      id: 'p-1',
      payload: {'id': 'p-1', 'name': 'updated'},
      operationId: 'op-update',
      operation: 'update',
      requestHash: 'update',
    );
    expect(db.entityRecord('catalog', 'p-1')?['version'], 2);
    expect(db.pendingSyncOperations().single.version, 2);
  });

  test('DioSyncTransport sends the entity record version', () async {
    Map<String, dynamic>? requestBody;
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(
        onRequest: (options, handler) {
          requestBody = (options.data as Map).cast<String, dynamic>();
          handler.resolve(Response<Map<String, dynamic>>(
            requestOptions: options,
            statusCode: 200,
            data: {
              'conflicts': [],
              'accepted': [
                {
                  'operationId': 'op-1',
                  'status': 'accepted',
                  'applied': true,
                  'entityType': 'catalog',
                  'entityId': 'p-1',
                  'version': 7,
                  'result': {'id': 'p-1'},
                },
              ],
            },
          ));
        },
      ));
    final operation = LocalSyncOperation(
      id: 'op-1',
      entityType: 'catalog',
      entityId: 'p-1',
      operation: 'update',
      payloadJson: '{"id":"p-1"}',
      version: 7,
      requestHash: 'hash',
      status: SyncOperationStatus.pending,
      attempts: 0,
      createdAtMs: 1,
      updatedAtMs: 1,
    );

    final result = await DioSyncTransport(dio).push(
      deviceId: 'device-1',
      operation: operation,
    );

    expect(result.status, SyncOperationStatus.applied);
    final sent = (requestBody?['operations'] as List).single as Map;
    expect(sent['version'], 7);
    expect(sent['operationId'], 'op-1');
    expect(result.remote?.version, 7);
  });

  test('DioSyncTransport replays a normal inventory receipt through the domain API', () async {
    RequestOptions? request;
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(
        onRequest: (options, handler) {
          request = options;
          handler.resolve(Response<Map<String, dynamic>>(
            requestOptions: options,
            statusCode: 201,
            data: {
              'id': 'receipt-1',
              'receiptNumber': 'GR-1',
              'totalMinor': 1000,
            },
          ));
        },
      ));
    final operation = LocalSyncOperation(
      id: 'receipt-operation-0001',
      entityType: 'inventory_receipt',
      entityId: 'company-1:warehouse-1:receipt-operation-0001',
      operation: 'inventory_receipt',
      payloadJson: jsonEncode({
        'companyId': 'company-1',
        'warehouseId': 'warehouse-1',
        'idempotencyKey': 'receipt-idempotency-0001',
        'type': 'opening',
        'reference': 'Opening count',
        'lines': [
          {'variantId': 'variant-1', 'quantity': 2, 'unitCostMinor': 500},
        ],
        'local_pending': true,
      }),
      version: 1,
      requestHash: 'hash',
      status: SyncOperationStatus.pending,
      attempts: 0,
      createdAtMs: 1,
      updatedAtMs: 1,
    );

    final result = await DioSyncTransport(dio).push(
      deviceId: 'device-1',
      operation: operation,
    );

    expect(result.status, SyncOperationStatus.applied);
    expect(request?.uri.path, '/companies/company-1/warehouses/warehouse-1/inventory/receipts');
    expect(request?.headers['Idempotency-Key'], 'receipt-idempotency-0001');
    expect(request?.data, {
      'type': 'opening',
      'reference': 'Opening count',
      'lines': [
        {'variantId': 'variant-1', 'quantity': 2, 'unitCostMinor': 500},
      ],
    });
    expect(result.remote?.payload['id'], 'receipt-1');
  });

  test('DioSyncTransport maps adjustments and never posts local-only movements', () async {
    final requests = <RequestOptions>[];
    final dio = Dio()
      ..interceptors.add(InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          handler.resolve(Response<Map<String, dynamic>>(
            requestOptions: options,
            statusCode: 201,
            data: {'id': 'adjustment-1', 'quantity': 1},
          ));
        },
      ));
    LocalSyncOperation operation(String id, Map<String, dynamic> payload) => LocalSyncOperation(
          id: id,
          entityType: 'inventory_adjustment',
          entityId: 'company-1:warehouse-1:$id',
          operation: 'adjust_stock',
          payloadJson: jsonEncode(payload),
          version: 1,
          requestHash: 'hash-$id',
          status: SyncOperationStatus.pending,
          attempts: 0,
          createdAtMs: 1,
          updatedAtMs: 1,
        );

    final applied = await DioSyncTransport(dio).push(
      deviceId: 'device-1',
      operation: operation('adjustment-operation-0001', {
        'companyId': 'company-1',
        'warehouseId': 'warehouse-1',
        'variantId': 'variant/1',
        'idempotencyKey': 'adjustment-idempotency-01',
        'direction': 'decrease',
        'reference': 'Count variance',
        'quantity': 1,
      }),
    );
    final rejected = await DioSyncTransport(dio).push(
      deviceId: 'device-1',
      operation: operation('local-adjustment-0001', {
        'companyId': 'company-1',
        'warehouseId': 'warehouse-1',
        'variantId': 'variant-1',
        'idempotencyKey': 'local-adjustment-id-01',
        'direction': 'decrease',
        'reference': 'Local count',
        'quantity': 1,
        'local_only': true,
        'unposted_local': true,
      }),
    );

    expect(applied.status, SyncOperationStatus.applied);
    expect(requests.single.uri.toString(), contains('/companies/company-1/warehouses/warehouse-1/inventory/adjustments/variant%2F1'));
    expect(requests.single.headers['Idempotency-Key'], 'adjustment-idempotency-01');
    expect(requests.single.data, {
      'direction': 'decrease',
      'reference': 'Count variance',
      'quantity': 1,
    });
    expect(rejected.status, SyncOperationStatus.failed);
    expect(rejected.failureClass, SyncFailureClass.permanent);
    expect(requests, hasLength(1));
  });

  test('manual invoice replay uses the accounting API and stable idempotency key', () async {
    RequestOptions? request;
    final dio = Dio()..interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      request = options;
      handler.resolve(Response<Map<String, dynamic>>(
        requestOptions: options,
        statusCode: 201,
        data: {
          'id': 'server-invoice-1', 'invoiceNumber': 'SI-202610-001',
          'status': 'issued', 'currency': 'JOD', 'totalMinor': 2500,
          'journalEntryId': 'journal-1', 'sourceType': 'manual_admin',
          'paymentMethod': 'credit', 'receiptId': null,
        },
      ));
    }));
    const key = 'manual-offline-idempotency-001';
    final operation = LocalSyncOperation(
      id: key, entityType: 'manual_sales_invoice', entityId: 'company-1:$key',
      operation: 'create', payloadJson: jsonEncode({
        'companyId': 'company-1', 'warehouseId': 'warehouse-1',
        'customerId': 'customer-1', 'paymentMethod': 'credit',
        'lines': [{'variantId': 'variant-1', 'quantity': 2, 'unitPriceMinor': 1250}],
        'idempotencyKey': key, 'local_pending': true,
      }),
      version: 1, requestHash: 'manual-invoice-request-hash',
      status: SyncOperationStatus.pending, attempts: 0, createdAtMs: 1, updatedAtMs: 1,
    );

    final result = await DioSyncTransport(dio).push(deviceId: 'device-1', operation: operation);
    expect(result.status, SyncOperationStatus.applied);
    expect(request?.path, '/companies/company-1/manual-invoices');
    expect(request?.headers['Idempotency-Key'], key);
    expect(request?.data, {
      'warehouseId': 'warehouse-1', 'customerId': 'customer-1',
      'paymentMethod': 'credit',
      'lines': [{'variantId': 'variant-1', 'quantity': 2, 'unitPriceMinor': 1250}],
    });
    expect(result.remote?.payload['id'], 'server-invoice-1');
    expect(result.remote?.payload['local_pending'], false);
  });

  test('push reconciliation applies an authoritative domain response at the local version', () async {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    LocalEntityStore(db).putAndQueue(
      type: 'inventory_receipt',
      id: 'receipt-1',
      payload: {'local_pending': true, 'reference': 'Opening count'},
      operationId: 'receipt-operation-0001',
      requestHash: 'hash',
    );
    final result = await SyncEngine(
      db,
      FakeTransport(
        pushResult: const SyncPushResult.applied(
          remote: SyncRemoteEntity(
            entityType: 'inventory_receipt',
            entityId: 'receipt-1',
            version: 1,
            payload: {'id': 'receipt-1', 'receiptNumber': 'GR-1'},
          ),
        ),
      ),
    ).runOnce();

    expect(result.pushed, 1);
    expect(db.entityRecord('inventory_receipt', 'receipt-1')?['payload_json'], contains('GR-1'));
    expect(db.pendingSyncCount(), 0);
  });
}

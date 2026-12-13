import 'dart:convert';
import 'dart:io';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/offline_repository_support.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('upgrades only missing outbox columns after inspecting the existing schema', () {
    final raw = sqlite3.openInMemory();
    raw.execute('''CREATE TABLE sync_operations (
      operation_id TEXT PRIMARY KEY, entity_type TEXT NOT NULL,
      entity_id TEXT NOT NULL, operation TEXT NOT NULL,
      payload_json TEXT NOT NULL, request_hash TEXT NOT NULL,
      status TEXT NOT NULL, attempts INTEGER NOT NULL DEFAULT 0,
      created_at_ms INTEGER NOT NULL, updated_at_ms INTEGER NOT NULL)''');
    final database = LocalDatabase.inMemoryForTest(raw);
    addTearDown(database.close);
    final columns = raw.select('PRAGMA table_info(sync_operations)');
    expect(columns.map((row) => row['name']), containsAll(<String>[
      'failure_class', 'lease_until_ms', 'next_attempt_at_ms',
    ]));
    expect(database.localSchemaVersion, 2);
  });

  test('local-first returns cached data when a background refresh fails', () async {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(database.close);
    final support = OfflineRepositorySupport(database);
    final result = await support.localFirst<String>(
      readLocal: () async => 'cached',
      refresh: () async => throw StateError('offline'),
    );
    expect(result, 'cached');
  });

  test('local schema registry declares the shared online/offline entity contract', () {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(database.close);
    expect(database.localSchemaVersion, 2);
    final rows = database.localEntityRegistryRows();
    expect(rows.map((row) => row['entity_type']), containsAll(<String>[
      'product', 'cart_line', 'order', 'admin_product', 'payment_receipt',
      'purchase_order', 'cost_center', 'connect_config',
    ]));
    final cart = rows.firstWhere((row) => row['entity_type'] == 'cart_line');
    expect(cart['can_create'], 1);
    expect(cart['can_update'], 1);
    expect(cart['can_delete'], 1);
    expect(cart['sync_enabled'], 1);
  });

  test('catalog cache persists in SQLite and reports TTL state', () {
    final path =
        '${Directory.systemTemp.path}/alaber-cache-test-${DateTime.now().microsecondsSinceEpoch}.sqlite';
    final fetched = DateTime.utc(2026, 10, 15, 12);
    final first = LocalDatabase.inMemoryForTest(sqlite3.open(path));
    first.writeJsonCache('catalog:products:co-1', [
      {'id': 'p-1', 'name_ar': 'منتج', 'price_minor': null},
    ], now: fetched);
    first.close();

    final reopened = LocalDatabase.inMemoryForTest(sqlite3.open(path));
    addTearDown(() {
      reopened.close();
      for (final suffix in ['', '-shm', '-wal']) {
        final file = File('$path$suffix');
        if (file.existsSync()) file.deleteSync();
      }
    });
    final fresh = reopened.readJsonCache(
      'catalog:products:co-1',
      now: fetched.add(const Duration(minutes: 10)),
    );
    expect(fresh?.isStale, isFalse);
    expect((fresh?.value as List).single['name_ar'], 'منتج');

    final stale = reopened.readJsonCache(
      'catalog:products:co-1',
      now: fetched.add(const Duration(hours: 2)),
    );
    expect(stale?.isStale, isTrue);
    expect(
      reopened.readJsonCache(
        'catalog:products:co-1',
        now: fetched.add(const Duration(days: 8)),
      ),
      isNull,
    );
  });

  test('catalog cache and entity prices survive opening an existing database', () {
    final path =
        '${Directory.systemTemp.path}/alaber-price-reset-${DateTime.now().microsecondsSinceEpoch}.sqlite';
    final first = LocalDatabase.inMemoryForTest(sqlite3.open(path));
    final product = {
      'id': 'p-1',
      'price_minor': 1250,
      'variants': [{'unit_price_minor': 900}],
    };
    first.writeJsonCache('catalog:products:company-1', [product]);
    first.upsertEntityRecord(
      entityType: 'product',
      entityId: 'p-1',
      version: 1,
      payload: product,
    );
    first.close();

    final raw = sqlite3.open(path);
    raw.execute("DELETE FROM sync_metadata WHERE key='catalog_prices_cleared_v1'");
    raw.close();
    final upgraded = LocalDatabase.inMemoryForTest(sqlite3.open(path));
    addTearDown(() {
      upgraded.close();
      for (final suffix in ['', '-shm', '-wal']) {
        final file = File('$path$suffix');
        if (file.existsSync()) file.deleteSync();
      }
    });
    final cached = (upgraded.readJsonCache('catalog:products:company-1')!.value as List).single as Map;
    expect(cached['id'], 'p-1');
    expect(cached['price_minor'], 1250);
    expect((cached['variants'] as List).single['unit_price_minor'], 900);
    final verification = sqlite3.open(path);
    addTearDown(verification.close);
    final entity = verification.select(
      "SELECT payload_json FROM entity_records WHERE entity_type='product' AND entity_id='p-1'",
    ).single;
    expect(jsonDecode(entity['payload_json'] as String), product);
  });

  test('sync outbox is durable, idempotent, and tracks local entities', () {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(database.close);

    database.setSyncMetadata('device_id', 'device-1');
    database.enqueueSyncOperation(
      operationId: 'operation-1',
      entityType: 'cart_line',
      entityId: 'line-1',
      operation: 'upsert',
      payload: {'quantity': 2},
      requestHash: 'hash-1',
      nowMs: 100,
    );
    expect(
      () => database.enqueueSyncOperation(
        operationId: 'operation-1',
        entityType: 'cart_line',
        entityId: 'line-1',
        operation: 'upsert',
        payload: {'quantity': 9},
        requestHash: 'hash-9',
        nowMs: 200,
      ),
      throwsStateError,
    );

    expect(database.syncMetadata('device_id'), 'device-1');
    expect(database.pendingSyncCount(), 1);
    expect(database.pendingSyncOperations().single.payloadJson, contains('2'));

    database.markSyncSending('operation-1');
    database.markSyncResult('operation-1', status: 'applied');
    expect(database.pendingSyncCount(), 0);

    database.upsertEntityRecord(
      entityType: 'cart_line',
      entityId: 'line-1',
      version: 1,
      payload: {'quantity': 2},
    );
    expect(database.syncMetadata('missing'), isNull);
  });

  test('network settings persist across database reopen', () {
    final path =
        '${Directory.systemTemp.path}/alaber-settings-test-${DateTime.now().microsecondsSinceEpoch}.sqlite';
    final first = LocalDatabase.inMemoryForTest(sqlite3.open(path));
    first.setAppSetting('network_mode', 'offline');
    first.setAppSetting('sync_on_wifi_only', 'true');
    first.setAppSetting('api_base_url', 'https://staging.example/v1');
    first.close();

    final reopened = LocalDatabase.inMemoryForTest(sqlite3.open(path));
    addTearDown(() {
      reopened.close();
      for (final suffix in ['', '-shm', '-wal']) {
        final file = File('$path$suffix');
        if (file.existsSync()) file.deleteSync();
      }
    });
    expect(reopened.appSetting('network_mode'), 'offline');
    expect(reopened.appSetting('sync_on_wifi_only'), 'true');
    expect(reopened.appSetting('api_base_url'), 'https://staging.example/v1');
  });
}

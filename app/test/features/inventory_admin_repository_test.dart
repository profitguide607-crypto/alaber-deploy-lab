import 'package:app/features/auth/auth_repository.dart';
import 'dart:convert';
import 'dart:typed_data';

import 'package:app/core/session/session_providers.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/catalog/inventory_admin_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

class _InventoryAdminSession extends SessionController {
  @override
  Future<SessionUser?> build() async => const SessionUser(
    id: 'test-admin', email: 'admin', isLocalAdmin: true, isLocalOnly: true);
}

class InventoryAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final body = options.method == 'POST'
        ? {'id': 'wh-1', 'code': 'NORTH'}
        : <dynamic>[];
    return ResponseBody.fromString(
      jsonEncode(body),
      options.method == 'POST' ? 201 : 200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('inventory admin repository uses company-scoped API routes and warehouse payload', () async {
    final adapter = InventoryAdapter();
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
      ..httpClientAdapter = adapter;
    final container = ProviderContainer(
      overrides: [
        sessionProvider.overrideWith(_InventoryAdminSession.new),
        dioProvider.overrideWithValue(dio),
        localDatabaseProvider.overrideWith((ref) async => database),
      ],
    );
    addTearDown(() {
      container.dispose();
      database.close();
    });

    await container.read(adminWarehousesProvider('company-1').future);
    await container.read(inventoryValuationProvider('company-1').future);
    final repository = container.read(inventoryAdminRepositoryProvider);
    await repository.stockVariants('company-1', query: 'SKU-1');
    await repository.movements('company-1', 'warehouse-1');
    await repository.auditTrail('company-1', 'warehouse-1');
    const receiptKey = 'receipt-idempotency-key-01';
    await repository.receiveStock('company-1', 'warehouse-1', {
      'type': 'opening',
      'reference': 'Opening count',
      'lines': [
        {'variantId': 'variant-1', 'quantity': 2, 'unitCostMinor': 500},
      ],
    }, receiptKey);
    const adjustmentKey = 'adjustment-idempotency-key-01';
    await repository.adjustStock('company-1', 'warehouse-1', 'variant-1', {
      'direction': 'decrease',
      'reference': 'Count variance',
      'quantity': 1,
    }, adjustmentKey);
    final body = {
      'code': 'NORTH',
      'nameAr': 'الشمال',
      'nameEn': 'North',
      'storefrontEnabled': true,
    };
    final result = await repository.createWarehouse('company-1', body);

    expect(adapter.requests.map((request) => request.uri.path), [
      '/v1/companies/company-1/warehouses',
      '/v1/companies/company-1/reports/inventory-valuation',
      '/v1/companies/company-1/inventory/variants',
      '/v1/companies/company-1/warehouses/warehouse-1/inventory/movements',
      '/v1/companies/company-1/warehouses/warehouse-1/inventory/audit',
      '/v1/companies/company-1/warehouses/warehouse-1/inventory/receipts',
      '/v1/companies/company-1/warehouses/warehouse-1/inventory/adjustments/variant-1',
      '/v1/companies/company-1/warehouses',
    ]);
    expect(adapter.requests[2].queryParameters, containsPair('q', 'SKU-1'));
    expect(adapter.requests[5].headers['Idempotency-Key'], receiptKey);
    expect(adapter.requests[6].headers['Idempotency-Key'], adjustmentKey);
    expect(adapter.requests.last.method, 'POST');
    expect(adapter.requests.last.data, body);
    expect(result['id'], 'wh-1');
  });

  test('inventory reads the local projection before a network refresh', () async {
    final adapter = InventoryAdapter();
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    LocalEntityStore(database).put(
      type: 'warehouse',
      id: 'company-1:local-wh',
      payload: {
        'id': 'local-wh',
        'code': 'LOCAL',
        'name_ar': 'محلي',
        'name_en': 'Local',
        'company_id': 'company-1',
        'is_active': 1,
      },
    );
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
      ..httpClientAdapter = adapter;
    final container = ProviderContainer(
      overrides: [
        sessionProvider.overrideWith(_InventoryAdminSession.new),
        dioProvider.overrideWithValue(dio),
        localDatabaseProvider.overrideWith((ref) async => database),
      ],
    );
    addTearDown(() {
      container.dispose();
      database.close();
    });

    final rows = await container
        .read(adminWarehousesProvider('company-1').future);
    expect(rows.single['code'], 'LOCAL');
  });

  test('local-only company creates and reads warehouses without Dio or outbox', () async {
    final adapter = InventoryAdapter();
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    LocalEntityStore(database).put(
      type: 'company',
      id: 'local-company',
      payload: {'id': 'local-company', 'local_only': true},
    );
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
      ..httpClientAdapter = adapter;
    final container = ProviderContainer(
      overrides: [
        sessionProvider.overrideWith(_InventoryAdminSession.new),
        dioProvider.overrideWithValue(dio),
        localDatabaseProvider.overrideWith((ref) async => database),
      ],
    );
    addTearDown(() {
      container.dispose();
      database.close();
    });

    final repository = container.read(inventoryAdminRepositoryProvider);
    await container.read(sessionProvider.future);
    expect(await repository.warehouses('local-company'), isEmpty);
    final input = {
      'code': 'LOCAL-NORTH',
      'nameAr': 'المستودع الحقيقي',
      'nameEn': 'Actual local warehouse',
      'storefrontEnabled': true,
    };
    final created = await repository.createWarehouse('local-company', input);
    final rows = await repository.warehouses('local-company');
    final received = await repository.receiveStock(
      'local-company',
      created['id'].toString(),
      {'type': 'opening', 'quantity': 4},
      'local-receipt-1',
    );
    final adjusted = await repository.adjustStock(
      'local-company',
      created['id'].toString(),
      'variant-1',
      {'direction': 'decrease', 'quantity': 1},
      'local-adjustment-1',
    );

    expect(adapter.requests, isEmpty);
    expect(created['id'], startsWith('local-company:local-LOCAL-NORTH-'));
    expect(created['company_id'], 'local-company');
    expect(created['name_ar'], input['nameAr']);
    expect(created['name_en'], input['nameEn']);
    expect(created['storefront_enabled'], isTrue);
    expect(created['is_active'], 1);
    expect(rows, hasLength(1));
    expect(rows.single['id'], created['id']);
    await expectLater(
      repository.createWarehouse('local-company', input),
      throwsA(predicate((error) =>
          (error as StateError).message == 'warehouse_code_exists')),
    );
    expect(await repository.warehouses('local-company'), hasLength(1));
    expect(database.pendingSyncOperations(), isEmpty);
    expect(received['local_only'], isTrue);
    expect(received['local_pending'], isTrue);
    expect(received['unposted_local'], isTrue);
    expect(received['posted'], isFalse);
    expect(received['pending_details']['status'], 'unposted_local');
    expect(adjusted['variant_id'], 'variant-1');
    expect(adjusted['pending_details']['idempotency_key'], 'local-adjustment-1');
    final movements = await repository.movements(
      'local-company',
      created['id'].toString(),
    );
    expect(movements, hasLength(2));
    expect(movements.every((row) => row['unposted_local'] == true), isTrue);
  });
}

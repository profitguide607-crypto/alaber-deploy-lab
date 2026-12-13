import 'dart:convert';
import 'dart:typed_data';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/core/sync/sync_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/cart/commerce_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

part 'commerce_repository_fixtures.dart';
part 'commerce_repository_checkout_cases.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'cart returns the local SQLite projection before contacting the API',
    () async {
      final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      database.setSyncMetadata('local_session_user_id', 'test-account');
      database.upsertEntityRecord(
        entityType: 'cart_line',
        entityId: commerceTestId(
          database,
          'variant-local',
          companyId: 'co-1',
          warehouseId: 'wh-1',
        ),
        version: 1,
        payload: {
          'variant_id': 'variant-local',
          'company_id': 'co-1',
          'warehouse_id': 'wh-1',
          'quantity': 2,
          'unit_price_minor': 1250,
          'currency': 'JOD',
        },
      );
      addTearDown(database.close);
      final adapter = CommerceAdapter();
      final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
        ..httpClientAdapter = adapter;
      final container = ProviderContainer(
        overrides: [
          dioProvider.overrideWithValue(dio),
          sessionProvider.overrideWith(_CartUser.new),
          localDatabaseProvider.overrideWith((ref) async => database),
        ],
      );
      addTearDown(container.dispose);
      await primeCartScope(container);

      final cart = await container.read(commerceRepositoryProvider).cart();

      expect(cart.single['variant_id'], 'variant-local');
      expect(adapter.requests, isEmpty);
    },
  );

  test(
    'cart subtotal uses minor units and rejects mixed currencies or overflow',
    () {
      expect(
        cartSubtotalMinor([
          {'currency': 'JOD', 'unit_price_minor': 125, 'quantity': 2},
          {'currency': 'JOD', 'unit_price_minor': 250, 'quantity': 1},
        ]),
        500,
      );
      expect(
        cartSubtotalMinor([
          {'currency': 'JOD', 'unit_price_minor': 100, 'quantity': 1},
          {'currency': 'USD', 'unit_price_minor': 100, 'quantity': 1},
        ]),
        isNull,
      );
      expect(
        cartSubtotalMinor([
          {
            'currency': 'JOD',
            'unit_price_minor': 9007199254740991,
            'quantity': 2,
          },
        ]),
        isNull,
      );
    },
  );

  _checkoutCases();

  test(
    'addToCart stores the server cart projection including product fields',
    () async {
      final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      database.setSyncMetadata('local_session_user_id', 'test-account');
      // المراجعة تصل بترويسة x-cart-revision على GET /cart ثم يُرسل PUT بالمراجعة نفسها،
      // وجلب السلة اللاحق فارغ [] بنفس المراجعة.
      final adapter = _PathAdapter();
      final container = _connected(database, adapter);
      await primeCartScope(container);
      await container.read(syncEngineProvider.future);

      await container
          .read(commerceRepositoryProvider)
          .addToCart(
            variantId: 'variant-7',
            quantity: 2,
            companyId: 'co-1',
            warehouseId: 'wh-1',
          );

      final payload = jsonDecode(
        database.entityRecord(
              'cart_line',
              commerceTestId(
                database,
                'variant-7',
                companyId: 'co-1',
                warehouseId: 'wh-1',
              ),
            )!['payload_json']
            as String,
      ) as Map<String, dynamic>;
      expect(payload['product_name'], 'Serum');
      expect(payload['variant_name'], '30 ml');
      expect(payload['available'], 8);
      expect(payload['local_pending'], isFalse);
    },
  );

  test('rejected addToCart does not leave a phantom cart line', () async {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    database.setSyncMetadata('local_session_user_id', 'test-account');
    final adapter = CommerceAdapter(
      response: '{"message":"out of stock"}',
      statusCode: 409,
    );
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
      ..httpClientAdapter = adapter;
    final container = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(dio),
        sessionProvider.overrideWith(_CartUser.new),
        localDatabaseProvider.overrideWith((ref) async => database),
      ],
    );
    addTearDown(container.dispose);
    await primeCartScope(container);
    addTearDown(database.close);

    await expectLater(
      container
          .read(commerceRepositoryProvider)
          .addToCart(
            variantId: 'variant-rejected',
            quantity: 2,
            companyId: 'co-1',
            warehouseId: 'wh-1',
          ),
      throwsA(
        isA<DioException>().having(
          (e) => e.response?.statusCode,
          'status',
          409,
        ),
      ),
    );
    expect(
      database.entityRecord(
        'cart_line',
        commerceTestId(
          database,
          'variant-rejected',
          companyId: 'co-1',
          warehouseId: 'wh-1',
        ),
      ),
      isNull,
    );
    expect(database.pendingSyncOperations(), isEmpty);
    expect(adapter.requests.single.method, 'GET');
    expect(adapter.requests.single.uri.path, '/v1/cart');
  });

  test(
    'offline order status queues a typed update and keeps cached order fields',
    () async {
      final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      database.setSyncMetadata('local_session_user_id', 'test-account');
      database.upsertEntityRecord(
        entityType: 'order',
        entityId: commerceTestId(
          database,
          'order-1',
          companyId: 'co-1',
          warehouseId: 'wh-1',
        ),
        version: 1,
        payload: {
          'id': 'order-1',
          'company_id': 'co-1',
          'status': 'pending',
          'total_minor': 2500,
          'items': [
            {'name_snapshot': 'Serum', 'quantity': 2},
          ],
        },
      );
      final adapter = CommerceAdapter(statusCode: 500);
      final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
        ..httpClientAdapter = adapter;
      final container = ProviderContainer(
        overrides: [
          dioProvider.overrideWithValue(dio),
          sessionProvider.overrideWith(_CartUser.new),
          localDatabaseProvider.overrideWith((ref) async => database),
        ],
      );
      container.read(selectedCompanyProvider.notifier).select('co-1');
      container.read(selectedWarehouseProvider.notifier).select('wh-1');
      addTearDown(container.dispose);
      await primeCartScope(container);
      addTearDown(database.close);

      await container
          .read(commerceRepositoryProvider)
          .changeOrderStatus('order-1', 'confirmed');
      final operation = database.pendingSyncOperations().single;
      final payload = jsonDecode(operation.payloadJson) as Map<String, dynamic>;
      expect(operation.operation, 'update');
      expect(payload['sync_action'], 'order_status');
      expect(payload['orderId'], 'order-1');
      expect(payload['companyId'], 'co-1');
      expect(payload['items'], isNotEmpty);
      expect(payload['total_minor'], 2500);
    },
  );

  test(
    'addToCart sends a PUT with variant, quantity, company and warehouse',
    () async {
      final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      database.setSyncMetadata('local_session_user_id', 'test-account');
      final adapter = _PathAdapter();
      final container = _connected(database, adapter);
      await primeCartScope(container);
      await container.read(syncEngineProvider.future);

      await container
          .read(commerceRepositoryProvider)
          .addToCart(
            variantId: 'variant-7',
            quantity: 2,
            companyId: 'co-1',
            warehouseId: 'wh-1',
          );

      expect(adapter.requests.map((r) => r.method), ['GET', 'PUT']);
      final request = adapter.requests.last;
      expect(request.headers['If-Match'], _revision);
      expect(request.method, 'PUT');
      expect(request.uri.path, '/v1/cart/items');
      expect(jsonDecode(jsonEncode(request.data)), {
        'variantId': 'variant-7',
        'quantity': 2,
        'companyId': 'co-1',
        'warehouseId': 'wh-1',
      });
    },
  );

  test(
    'account and company switching never exposes another commerce cache scope',
    () async {
      final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      database.setSyncMetadata('local_session_user_id', 'account-a');
      final local = LocalEntityStore(database);
      const scopeA = 'account=account-a;company=co-1;warehouse=wh-1';
      local.put(
        type: 'cart_line',
        id: 'variant-scoped',
        scope: scopeA,
        payload: {
          'variant_id': 'variant-scoped',
          'company_id': 'co-1',
          'warehouse_id': 'wh-1',
          'quantity': 3,
        },
      );
      final adapter = CommerceAdapter(response: '[]');
      final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
        ..httpClientAdapter = adapter;
      final container = ProviderContainer(
        overrides: [
          dioProvider.overrideWithValue(dio),
          sessionProvider.overrideWith(() => _CartUser('account-a')),
          localDatabaseProvider.overrideWith((ref) async => database),
        ],
      );
      addTearDown(container.dispose);
      await primeCartScope(container);
      addTearDown(database.close);
      container.read(selectedCompanyProvider.notifier).select('co-1');
      container.read(selectedWarehouseProvider.notifier).select('wh-1');
      expect(
        (await container.read(commerceRepositoryProvider).cart())
            .single['quantity'],
        3,
      );

      container.read(selectedCompanyProvider.notifier).select('co-2');
      expect(await container.read(commerceRepositoryProvider).cart(), isEmpty);
      ((container.read(sessionProvider.notifier)) as _CartUser).switchTo(
        'account-b',
      );
      database.setSyncMetadata('local_session_user_id', 'account-b');
      container.read(selectedCompanyProvider.notifier).select('co-1');
      expect(await container.read(commerceRepositoryProvider).cart(), isEmpty);
    },
  );
}

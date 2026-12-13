import 'dart:convert';
import 'dart:typed_data';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/catalog/catalog_admin_repository.dart';
import 'package:app/features/catalog/catalog_repository.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

class _NoNetworkAdapter implements HttpClientAdapter {
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    return ResponseBody.fromString(
      jsonEncode(const <String, dynamic>{}),
      500,
      headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
    );
  }

  @override
  void close({bool force = false}) {}
}

class _LocalAdminSessionController extends SessionController {
  @override
  Future<SessionUser?> build() async => const SessionUser(
    id: 'local-admin',
    email: 'admin',
    isLocalAdmin: true,
    isLocalOnly: true,
  );
}

class _NoSessionController extends SessionController {
  @override
  Future<SessionUser?> build() async => null;
}

void main() {
  test('local-only catalog CRUD is SQLite-only and creates public/admin projections', () async {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    final adapter = _NoNetworkAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
      ..httpClientAdapter = adapter;
    final store = LocalEntityStore(database);
    store.put(
      type: 'company',
      id: 'local-company',
      payload: const {
        'id': 'local-company',
        'company_id': 'local-company',
        'local_only': true,
        'currency': 'JOD',
        'functional_currency': 'JOD',
      },
    );
    store.put(
      type: 'currency',
      id: 'JOD',
      payload: const {'code': 'JOD', 'minor_unit': 2},
    );
    store.put(
      type: 'warehouse',
      id: 'local-company:main',
      payload: const {
        'id': 'local-company:main',
        'company_id': 'local-company',
        'code': 'MAIN',
        'name_ar': 'المستودع الرئيسي',
      },
    );
    final container = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(dio),
        localDatabaseProvider.overrideWith((ref) async => database),
        sessionProvider.overrideWith(_NoSessionController.new),
      ],
    );
    addTearDown(() {
      container.dispose();
      database.close();
    });

    final repository = container.read(catalogAdminRepositoryProvider);
    final category = await repository.createCategory('local-company', {
      'slug': 'care',
      'nameAr': 'العناية',
      'nameEn': 'Care',
    });
    final product = await repository.createProduct('local-company', {
      'categoryId': category['id'],
      'slug': 'serum',
      'sku': 'SERUM-1',
      'nameAr': 'سيروم',
      'nameEn': 'Serum',
      'variants': const [
        {
          'sku': 'SERUM-1-S',
          'name': 'Small',
          'itemKind': 'stock',
          'priceMinor': 1000,
        },
      ],
    });
    final productId = product['id'].toString();
    final variantId = (product['variants'] as List).single['id'].toString();

    final storeRepository = container.read(catalogRepositoryProvider);
    final immediatelyVisible = await storeRepository.products(
      companyId: 'local-company',
      warehouseId: 'local-company:main',
    );
    expect(immediatelyVisible, hasLength(1));
    expect(immediatelyVisible.single.id, productId);
    expect(immediatelyVisible.single.priceMinor, 1000);
    expect(immediatelyVisible.single.currency, 'JOD');
    expect(immediatelyVisible.single.availabilityKnown, isFalse);

    final updated = await repository.updateProduct('local-company', productId, {
      'nameEn': 'Updated serum',
      'categoryId': category['id'],
    });
    expect(updated['name_en'], 'Updated serum');
    expect(updated['local_only'], isTrue);
    expect(updated['price_minor'], 1000);
    expect(updated.containsKey('in_stock'), isFalse);

    final priced = await repository.setPrice('local-company', variantId, 1250);
    expect(priced['amount_minor'], 1250);
    final updatedStoreProduct = (await storeRepository.products(
      companyId: 'local-company',
      warehouseId: 'local-company:main',
    )).single;
    expect(updatedStoreProduct.priceMinor, 1250);
    final published = await repository.publish('local-company', productId);
    expect(published['status'], 'active');

    final publicCategory = store.get('category', category['id'].toString());
    final adminCategory = store.get(
      'admin_category',
      'local-company:${category['id']}',
    );
    final publicProduct = store.get('product', productId);
    final adminProduct = store.get('admin_product', 'local-company:$productId');
    expect(publicCategory, isNotNull);
    expect(adminCategory, isNotNull);
    expect(publicProduct, isNotNull);
    expect(adminProduct, isNotNull);
    expect(
      database.entityRecord('category', category['id'].toString()),
      isNotNull,
    );
    expect(database.entityRecord('product', productId), isNotNull);
    expect(
      database.entityRecord('admin_product', 'local-company:$productId'),
      isNotNull,
    );
    expect(publicProduct?['company_id'], 'local-company');
    expect(publicProduct?['slug'], 'serum');
    expect(publicProduct?['category'], category['id']);
    expect(publicProduct?['local_only'], isTrue);
    expect((publicProduct?['variants'] as List).single['price_minor'], 1250);
    expect(publicProduct?.containsKey('in_stock'), isFalse);
    expect((await repository.products('local-company')).single['id'], productId);
    expect(adapter.calls, 0);
    expect(database.pendingSyncOperations(), isEmpty);
  });

  test('local admin saves categories locally without a company marker', () async {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    final adapter = _NoNetworkAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
      ..httpClientAdapter = adapter;
    LocalEntityStore(database).put(
      type: 'company',
      id: 'company-1',
      payload: const {'id': 'company-1', 'currency': 'JOD'},
    );
    final container = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(dio),
        localDatabaseProvider.overrideWith((ref) async => database),
        sessionProvider.overrideWith(_LocalAdminSessionController.new),
      ],
    );
    addTearDown(() {
      container.dispose();
      database.close();
    });

    final category = await container
        .read(catalogAdminRepositoryProvider)
        .createCategory('company-1', {'nameAr': 'العناية'});

    expect(category['local_only'], isTrue);
    expect(adapter.calls, 0);
    expect(database.pendingSyncOperations(), isEmpty);
    expect(
      LocalEntityStore(database).get('category', category['id'].toString()),
      isNotNull,
    );
  });
}

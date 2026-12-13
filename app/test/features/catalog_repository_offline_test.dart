import 'dart:convert';

import 'package:app/core/session/session_providers.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/catalog/catalog_repository.dart';
import 'package:app/features/catalog/product_detail_screen.dart';
import 'catalog_repository_test_support.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test(
    'local-only public catalog reads all known entities without Dio requests',
    () async {
      final adapter = CatalogAdapter();
      final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      final local = LocalEntityStore(database);
      local.put(
        type: 'company',
        id: 'local-company',
        payload: const {
          'id': 'local-company',
          'name_ar': 'شركة محلية',
          'name_en': 'Local company',
          'currency': 'JOD',
          'local_only': true,
        },
      );
      local.put(
        type: 'category',
        id: 'care',
        payload: const {
          'id': 'care',
          'slug': 'care',
          'name_ar': 'العناية',
          'name_en': 'Care',
          'company_id': 'local-company',
        },
      );
      local.put(
        type: 'brand',
        id: 'novaclear',
        payload: const {
          'slug': 'novaclear',
          'name': 'NovaClear',
          'company_id': 'local-company',
        },
      );
      local.put(
        type: 'warehouse',
        id: 'warehouse-1',
        payload: const {
          'id': 'warehouse-1',
          'name_ar': 'المستودع المحلي',
          'name_en': 'Local warehouse',
          'companyId': 'local-company',
        },
      );
      local.put(
        type: 'product',
        id: 'product-1',
        payload: const {
          'id': 'product-1',
          'slug': 'local-serum',
          'company_id': 'local-company',
          'warehouse_id': 'warehouse-1',
          'category': 'care',
          'category_name': 'Care',
          'brand_name': 'NovaClear',
          'name_ar': 'سيروم محلي',
          'name_en': 'Local serum',
          'sku': 'LOCAL-1',
          'currency': 'JOD',
          'price_minor': 1250,
          'in_stock': 1,
          'variants': [
            {
              'id': 'local-variant',
              'name': 'One',
              'price_minor': 1250,
              'currency': 'JOD',
              'in_stock': 1,
            },
          ],
        },
      );
      local.put(
        type: 'product',
        id: 'product-draft',
        payload: const {
          'id': 'product-draft',
          'slug': 'draft-item',
          'company_id': 'local-company',
          'name_ar': 'مسودة',
          'name_en': 'Draft item',
          'status': 'draft',
        },
      );
      final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
        ..httpClientAdapter = adapter;
      final container = ProviderContainer(
        overrides: [
          sessionProvider.overrideWith(NoSessionController.new),
          dioProvider.overrideWithValue(dio),
          localDatabaseProvider.overrideWith((ref) async => database),
        ],
      );
      addTearDown(() {
        container.dispose();
        database.close();
      });
      container.read(selectedCompanyProvider.notifier).select('local-company');
      container.read(selectedWarehouseProvider.notifier).select('warehouse-1');

      final companies = await container.read(companiesProvider.future);
      final categories = await container.read(categoriesProvider.future);
      final brands = await container.read(catalogBrandsProvider.future);
      final warehouses = await container.read(
        warehousesProvider('local-company').future,
      );
      final products = await container.read(
        productsProvider(const CatalogQuery(companyId: 'local-company')).future,
      );
      final detail = await container.read(
        productDetailProvider(
          const ProductScope('local-serum', 'local-company', 'warehouse-1'),
        ).future,
      );
      final detailById = await container
          .read(catalogRepositoryProvider)
          .product(
            'product-1',
            companyId: 'local-company',
            warehouseId: 'warehouse-1',
          );

      expect(companies.single.id, 'local-company');
      expect(categories.single.slug, 'care');
      expect(brands.single.slug, 'novaclear');
      expect(warehouses.single.id, 'warehouse-1');
      expect(products.single.slug, 'local-serum');
      expect(products.single.priceMinor, 1250);
      expect(
        await container
            .read(catalogRepositoryProvider)
            .product('draft-item', companyId: 'local-company'),
        isEmpty,
      );
      expect(detail['id'], 'product-1');
      expect(detailById['slug'], 'local-serum');
      expect(adapter.requests, 0);
    },
  );

  test('local identity ignores a stale remote company selection without network requests', () async {
    final adapter = CatalogAdapter();
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    LocalEntityStore(database).put(
      type: 'company',
      id: 'local-company',
      payload: const {'id': 'local-company', 'local_only': true},
    );
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
      ..httpClientAdapter = adapter;
    final container = ProviderContainer(
      overrides: [
        sessionProvider.overrideWith(LocalSessionController.new),
        dioProvider.overrideWithValue(dio),
        localDatabaseProvider.overrideWith((ref) async => database),
      ],
    );
    addTearDown(() {
      container.dispose();
      database.close();
    });
    container.read(selectedCompanyProvider.notifier).select('remote-company');

    expect(await container.read(companiesProvider.future), hasLength(1));
    expect(await container.read(currenciesProvider.future), isEmpty);
    expect(await container.read(categoriesProvider.future), isEmpty);
    expect(await container.read(catalogBrandsProvider.future), isEmpty);
    expect(
      await container.read(warehousesProvider('remote-company').future),
      isEmpty,
    );
    expect(
      await container.read(
        productsProvider(const CatalogQuery(companyId: 'remote-company'))
            .future,
      ),
      isEmpty,
    );
    expect(
      await container
          .read(catalogRepositoryProvider)
          .product('remote-product', companyId: 'remote-company'),
      isEmpty,
    );
    expect(adapter.requests, 0);
  });

  test('offline catalog keeps brands, categories, details, and sort scoped by company', () async {
    final adapter = CatalogAdapter()..offline = true;
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    final local = LocalEntityStore(database);
    for (final companyId in ['company-a', 'company-b']) {
      local.put(
        type: 'company',
        id: companyId,
        payload: {'id': companyId, 'name_en': companyId},
      );
      local.put(
        type: 'category',
        id: '$companyId-category',
        payload: {
          'id': '$companyId-category',
          'slug': '$companyId-category',
          'name_en': companyId,
          'company_id': companyId,
        },
      );
      local.put(
        type: 'brand',
        id: '$companyId-brand',
        payload: {
          'slug': '$companyId-brand',
          'name': companyId,
          'company_id': companyId,
        },
      );
      local.put(
        type: 'product_detail',
        id: '$companyId-detail',
        payload: {
          'id': '$companyId-product',
          'slug': 'shared-slug',
          'name_en': companyId,
          'company_id': companyId,
          'warehouse_id': '$companyId-warehouse',
          'variants': [
            {'id': '$companyId-variant', 'price_minor': 1000},
          ],
        },
      );
    }
    for (final entry in [('expensive', 3000), ('cheap', 1000)]) {
      local.put(
        type: 'product',
        id: 'company-a-${entry.$1}',
        payload: {
          'id': 'company-a-${entry.$1}',
          'slug': entry.$1,
          'company_id': 'company-a',
          'warehouse_id': 'company-a-warehouse',
          'name_en': entry.$1,
          'price_minor': entry.$2,
        },
      );
    }
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
      ..httpClientAdapter = adapter;
    final container = ProviderContainer(
      overrides: [
        sessionProvider.overrideWith(NoSessionController.new),
        networkSettingsProvider.overrideWith(
          CatalogOfflineNetworkSettingsController.new,
        ),
        dioProvider.overrideWithValue(dio),
        localDatabaseProvider.overrideWith((ref) async => database),
      ],
    );
    addTearDown(() {
      container.dispose();
      database.close();
    });

    container.read(selectedCompanyProvider.notifier).select('company-a');
    final categoriesA = await container.read(categoriesProvider.future);
    final brandsA = await container.read(catalogBrandsProvider.future);
    final detailA = await container
        .read(catalogRepositoryProvider)
        .product(
          'shared-slug',
          companyId: 'company-a',
          warehouseId: 'company-a-warehouse',
        );
    final sorted = await container.read(
      productsProvider(
        const CatalogQuery(
          companyId: 'company-a',
          warehouseId: 'company-a-warehouse',
          sort: 'price_asc',
        ),
      ).future,
    );

    expect(categoriesA.single.slug, 'company-a-category');
    expect(brandsA.single.slug, 'company-a-brand');
    expect(detailA['name_en'], 'company-a');
    expect(sorted.map((product) => product.priceMinor), [1000, 3000]);
    expect(adapter.requests, 0);

    container.read(selectedCompanyProvider.notifier).select('company-b');
    final categoriesB = await container.read(categoriesProvider.future);
    final brandsB = await container.read(catalogBrandsProvider.future);
    final detailB = await container
        .read(catalogRepositoryProvider)
        .product(
          'shared-slug',
          companyId: 'company-b',
          warehouseId: 'company-b-warehouse',
        );
    expect(categoriesB.single.slug, 'company-b-category');
    expect(brandsB.single.slug, 'company-b-brand');
    expect(detailB['name_en'], 'company-b');
  });

  test('offline catalog serves a valid product cache when the local projection is missing', () async {
    final adapter = CatalogAdapter();
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    database.writeJsonCache(
      'catalog:products:${jsonEncode(['company-cache', null, null, 0])}',
      const [
        {
          'id': 'cached-product',
          'slug': 'cached-serum',
          'name_ar': 'منتج مخزن',
          'name_en': 'Cached serum',
          'category_name': 'Care',
          'brand_name': 'NovaClear',
        },
      ],
    );
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
      ..httpClientAdapter = adapter;
    final container = ProviderContainer(
      overrides: [
        sessionProvider.overrideWith(NoSessionController.new),
        networkSettingsProvider.overrideWith(
          CatalogOfflineNetworkSettingsController.new,
        ),
        dioProvider.overrideWithValue(dio),
        localDatabaseProvider.overrideWith((ref) async => database),
      ],
    );
    addTearDown(() {
      container.dispose();
      database.close();
    });

    final products = await container.read(
      productsProvider(const CatalogQuery(companyId: 'company-cache')).future,
    );
    expect(products.single.slug, 'cached-serum');
    expect(products.single.isCached, isTrue);
    expect(adapter.requests, 0);
  });
}

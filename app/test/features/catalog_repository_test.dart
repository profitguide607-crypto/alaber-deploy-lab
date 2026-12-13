import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/catalog/catalog_repository.dart';
import 'catalog_repository_test_support.dart';
import 'package:app/features/catalog/catalog_admin_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('catalog repository sends server-side query and parses minor units and bilingual names', () async {
    final adapter = CatalogAdapter();
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
      ..httpClientAdapter = adapter;
    final container = ProviderContainer(
      overrides: [
        sessionProvider.overrideWith(NoSessionController.new),
        networkSettingsProvider.overrideWith(
          CatalogOnlineNetworkSettingsController.new,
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
      productsProvider(
        const CatalogQuery(
          companyId: 'company-1',
          text: 'serum',
          category: 'care',
          warehouseId: 'warehouse-1',
          brand: 'novaclear',
          minPriceMinor: 1000,
          maxPriceMinor: 3000,
          sort: 'price_asc',
          inStockOnly: true,
          offset: 30,
        ),
      ).future,
    );

    expect(adapter.lastRequest?.uri.path, '/v1/catalog/products');
    expect(
      adapter.lastRequest?.queryParameters,
      containsPair('companyId', 'company-1'),
    );
    expect(adapter.lastRequest?.queryParameters, containsPair('q', 'serum'));
    expect(
      adapter.lastRequest?.queryParameters,
      containsPair('category', 'care'),
    );
    expect(
      adapter.lastRequest?.queryParameters,
      containsPair('warehouseId', 'warehouse-1'),
    );
    expect(
      adapter.lastRequest?.queryParameters,
      containsPair('brand', 'novaclear'),
    );
    expect(
      adapter.lastRequest?.queryParameters,
      containsPair('minPrice', 1000),
    );
    expect(
      adapter.lastRequest?.queryParameters,
      containsPair('maxPrice', 3000),
    );
    expect(
      adapter.lastRequest?.queryParameters,
      containsPair('sort', 'price_asc'),
    );
    expect(
      adapter.lastRequest?.queryParameters,
      containsPair('inStockOnly', true),
    );
    expect(adapter.lastRequest?.queryParameters, containsPair('offset', 30));
    expect(products.single.nameFor(true), 'سيروم');
    expect(products.single.nameFor(false), 'Serum');
    expect(products.single.priceMinor, 18500);
    expect(products.single.brandName, 'NovaClear');
    expect(products.single.inStock, isTrue);
    final cached = database.readJsonCache(
      'catalog:products:["company-1","warehouse-1","serum","care","novaclear",1000,3000,"price_asc",true,30]',
    );
    expect(cached?.value.toString(), isNot(contains('18500')));
    final brands = await container.read(catalogBrandsProvider.future);
    expect(adapter.lastRequest?.uri.path, '/v1/catalog/brands');
    expect(brands.single.slug, 'novaclear');
  });

  test('Online products refresh remains active when a local projection exists', () async {
    final adapter = CatalogAdapter();
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    LocalEntityStore(database).put(
      type: 'product',
      id: 'company-1:local-product',
      payload: const {
        'id': 'local-product',
        'slug': 'local-serum',
        'company_id': 'company-1',
        'name_en': 'Local serum',
        'price_minor': 100,
      },
    );
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
      ..httpClientAdapter = adapter;
    final container = ProviderContainer(
      overrides: [
        sessionProvider.overrideWith(NoSessionController.new),
        networkSettingsProvider.overrideWith(
          CatalogOnlineNetworkSettingsController.new,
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
      productsProvider(const CatalogQuery(companyId: 'company-1')).future,
    );

    expect(adapter.requests, 1);
    expect(adapter.lastRequest?.uri.path, '/v1/catalog/products');
    expect(products.single.slug, 'serum');
    expect(products.single.priceMinor, 18500);
  });

  test(
    'network outage falls back to complete SQLite catalog records',
    () async {
      final adapter = CatalogAdapter();
      final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
        ..httpClientAdapter = adapter;
      final container = ProviderContainer(
        overrides: [
          sessionProvider.overrideWith(NoSessionController.new),
          networkSettingsProvider.overrideWith(
            CatalogOnlineNetworkSettingsController.new,
          ),
          dioProvider.overrideWithValue(dio),
          localDatabaseProvider.overrideWith((ref) async => database),
        ],
      );
      addTearDown(() {
        container.dispose();
        database.close();
      });
      const query = CatalogQuery(companyId: 'company-1');
      final first = await container.read(productsProvider(query).future);
      expect(first.single.priceMinor, 18500);
      adapter.offline = true;
      container.invalidate(productsProvider(query));
      final cached = await container.read(productsProvider(query).future);
      expect(cached.single.isCached, isFalse);
      expect(cached.single.nameFor(false), 'Serum');
      expect(cached.single.priceMinor, 18500);
      expect(cached.single.availabilityKnown, isTrue);
      expect(cached.single.inStock, isTrue);
    },
  );

  test(
    'product detail SQLite record keeps price and inventory offline',
    () async {
      final adapter = CatalogAdapter();
      final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
        ..httpClientAdapter = adapter;
      final container = ProviderContainer(
        overrides: [
          sessionProvider.overrideWith(NoSessionController.new),
          networkSettingsProvider.overrideWith(
            CatalogOnlineNetworkSettingsController.new,
          ),
          dioProvider.overrideWithValue(dio),
          localDatabaseProvider.overrideWith((ref) async => database),
        ],
      );
      addTearDown(() {
        container.dispose();
        database.close();
      });
      final repository = container.read(catalogRepositoryProvider);
      final online = await repository.product('serum', companyId: 'company-1');
      expect((online['variants'] as List).single['price_minor'], 18500);
      adapter.offline = true;
      final offline = await repository.product('serum', companyId: 'company-1');
      expect(offline['_cached'], isTrue);
      expect(offline['_local_source'], isTrue);
      expect((offline['variants'] as List).single['price_minor'], 18500);
      expect((offline['variants'] as List).single['in_stock'], 1);
    },
  );

  test(
    'catalog product list serves the local projection before refresh',
    () async {
      final adapter = CatalogAdapter()..offline = true;
      final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      LocalEntityStore(database).put(
        type: 'admin_product',
        id: 'company-1:local-product',
        payload: {
          'id': 'local-product',
          'company_id': 'company-1',
          'name_ar': 'منتج محلي',
          'name_en': 'Local product',
          'sku': 'LOCAL-1',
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

      final repository = container.read(catalogAdminRepositoryProvider);
      final rows = await repository.products('company-1');
      expect((rows.single as Map)['sku'], 'LOCAL-1');
    },
  );
}

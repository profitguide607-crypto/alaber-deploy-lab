import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/core/authorization/permission_policy.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/catalog/engine/catalog_engine_models.dart';
import 'package:app/features/catalog/engine/catalog_engine_repository.dart';
import 'package:app/features/catalog/engine/catalog_stock.dart';
import 'package:app/core/local_offline/neutral_company_defaults.dart';

SessionUser _admin() => SessionUser.fromJson(<String, dynamic>{
      'id': 'u-admin',
      'email': 'admin',
      'is_local_admin': true,
      'companyRoles': <dynamic>[
        <String, dynamic>{
          'companyId': 'cmp-alaber',
          'roles': <String>['admin'],
          'permissions': <String>['catalog:read', 'catalog:write'],
        },
      ],
    });

CatalogEngineDraft _draft({String? company, String? warehouse, int price = 15000}) =>
    CatalogEngineDraft(
      sku: 'SKU-T1',
      nameAr: 'منتج اختبار',
      companyId: company,
      warehouseId: warehouse,
      currency: 'YER',
      salePrice: price,
      costPrice: 9000,
      stockQty: 5,
      images: const <CatalogEngineImage>[
        CatalogEngineImage(
          id: 'img-1',
          reference: 'asset:assets/products/ALA-MCCM-001.jpg',
          isPrimary: true,
        ),
      ],
    );

void main() {
  test('المدير المحلي يفتح كل مسارات الإدارة', () {
    final SessionUser admin = _admin();
    for (final String path in <String>[
      '/admin/catalog',
      '/admin/inventory',
      '/admin/currencies',
      '/admin/accounts',
      '/admin/banks',
      '/admin/reports',
      '/admin/users',
    ]) {
      expect(PermissionPolicy.route(admin, path, companyId: 'cmp-alaber'),
          isTrue, reason: path);
    }
  });

  test('الكتابة الثانية بنفس الإصدار لا تُهمَل (سبب رفض الحفظ)', () {
    final LocalDatabase db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    final LocalEntityStore store = LocalEntityStore(db);
    store.put(type: 'widget', id: 'w1', payload: <String, dynamic>{'v': 1});
    store.put(type: 'widget', id: 'w1', payload: <String, dynamic>{'v': 2});
    store.put(type: 'widget', id: 'w1', payload: <String, dynamic>{'v': 3});
    expect(store.get('widget', 'w1')!['v'], 3);
    expect(db.entityRecord('widget', 'w1')!['version'], 3);
  });

  test('الحفظ يعمل بقيَم الشركة/المستودع الصريحة (عقد R108)', () {
    final LocalDatabase db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    final LocalEntityStore store = LocalEntityStore(db);
    store.put(type: 'company', id: 'cmp-alaber', payload: <String, dynamic>{'id': 'cmp-alaber', 'local_only': true, 'is_active': true, 'currency': 'YER', 'functional_currency': 'YER'});
    store.put(type: 'warehouse', id: 'wh-main-cmp-alaber', payload: <String, dynamic>{'id': 'wh-main-cmp-alaber', 'company_id': 'cmp-alaber', 'code': 'MAIN', 'is_active': true});
    seedNeutralCompanyDefaults(store, 'cmp-alaber', 'YER');
    final CatalogEngineRepository repo = CatalogEngineRepository(store);

    final CatalogSaveResult result = repo.save(
      _draft(company: 'cmp-alaber', warehouse: 'wh-main-cmp-alaber'),
      actor: 'u-admin',
      operationId: 'op-test-save-with-inference-0001',
      expectedQuantity: 0,
    );
    expect(result.persisted, isTrue);
    expect(result.percent, 100);

    final List<CatalogEngineDraft> rows = repo.products(companyId: 'cmp-alaber');
    expect(rows.length, 1);
    expect(rows.single.nameAr, 'منتج اختبار');
  });

  test('تعديل السعر يظهر بعد إعادة القراءة (استمرارية الحفظ)', () {
    final LocalDatabase db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    final LocalEntityStore store = LocalEntityStore(db);
    store.put(type: 'company', id: 'cmp-alaber', payload: <String, dynamic>{'id': 'cmp-alaber', 'local_only': true, 'is_active': true, 'currency': 'YER', 'functional_currency': 'YER'});
    store.put(type: 'warehouse', id: 'wh-main-cmp-alaber', payload: <String, dynamic>{'id': 'wh-main-cmp-alaber', 'company_id': 'cmp-alaber', 'code': 'MAIN', 'is_active': true});
    seedNeutralCompanyDefaults(store, 'cmp-alaber', 'YER');
    final CatalogEngineRepository repo = CatalogEngineRepository(store);
    final CatalogSaveResult first = repo.save(
      _draft(company: 'cmp-alaber', warehouse: 'wh-main-cmp-alaber'),
      actor: 'u-admin',
      operationId: 'op-test-price-persist-00000002',
      expectedQuantity: 0,
    );
    final CatalogEngineDraft saved = repo.products(companyId: 'cmp-alaber').single;

    final CatalogSaveResult second = repo.save(
      saved.copyWith(salePrice: 22000),
      actor: 'u-admin',
      operationId: 'op-test-price-persist-00000003',
    );
    expect(second.persisted, isTrue);

    final LocalEntityStore fresh = LocalEntityStore(db);
    final Map<String, dynamic> row = fresh.get(CatalogEngineRepository.productType, first.productId)!;
    expect(row['price_minor'], 22000);
  });

  test('ترحيل المخزون يُنشئ حركة واحدة فقط', () {
    final LocalDatabase db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    final LocalEntityStore store = LocalEntityStore(db);
    store.put(type: 'company', id: 'cmp-alaber', payload: <String, dynamic>{'id': 'cmp-alaber', 'local_only': true, 'is_active': true, 'currency': 'YER', 'functional_currency': 'YER'});
    store.put(type: 'warehouse', id: 'wh-main-cmp-alaber', payload: <String, dynamic>{'id': 'wh-main-cmp-alaber', 'company_id': 'cmp-alaber', 'code': 'MAIN', 'is_active': true});
    seedNeutralCompanyDefaults(store, 'cmp-alaber', 'YER');
    final StockBook stock = StockBook(store);
    final CatalogSaveResult r =
        CatalogEngineRepository(store, stock: stock).save(
          _draft(company: 'cmp-alaber', warehouse: 'wh-main-cmp-alaber'),
          actor: 'u-admin',
          operationId: 'op-test-stock-single-move-0001',
      expectedQuantity: 0,
        );
    expect(r.stockPosted, isTrue);
    expect(store.list('catalog_stock_move').length, 1);
  });
}

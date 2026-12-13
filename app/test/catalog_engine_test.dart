import 'package:sqlite3/sqlite3.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/catalog/catalog_models.dart';
import 'package:app/features/accounting/default_chart_of_accounts.dart';
import 'package:app/features/catalog/engine/catalog_engine_models.dart';
import 'package:app/features/catalog/engine/catalog_engine_repository.dart';
import 'package:app/features/catalog/engine/catalog_pricing.dart';
import 'package:app/features/catalog/engine/catalog_stock.dart';

CatalogEngineDraft _draft({
  String? companyId = 'cmp-alaber',
  String? warehouseId = 'wh-main',
  int sale = 15000,
  int cost = 9000,
  int stock = 40,
  String sku = 'ALA-TEST-001',
}) => CatalogEngineDraft(
  sku: sku,
  nameAr: 'كوكيتل الشعر',
  nameEn: 'Hair Cocktail',
  description: 'منتج اختبار للتحقق من دورة الحفظ الكاملة في محرك الكتالوج: تحقق، كتابة، ترحيل مخزون، ظهور في المتجر.',
  companyId: companyId,
  warehouseId: warehouseId,
  currency: 'YER',
  costPrice: cost,
  salePrice: sale,
  stockQty: stock,
  images: const <CatalogEngineImage>[
    CatalogEngineImage(
      id: 'img-1',
      reference: 'asset:assets/products/ALA-MCCM-001.jpg',
      isPrimary: true,
    ),
  ],
);

/// Seeds the ownership rows the engine *requires*:
/// `save` rejects a draft whose company row is missing, not `local_only`, or
/// inactive (`catalogue_local_company_required`), and rejects a warehouse row
/// that is missing, belongs to another company, or is inactive
/// (`catalogue_warehouse_scope_invalid`).
/// These fixtures model the real local tenant, so the guard stays exactly as
/// strict as in production. Nothing here relaxes a rule.
void _seedScope(LocalEntityStore store, {bool withWarehouse = true}) {
  store.put(
    type: 'company',
    id: 'cmp-alaber',
    payload: {
      'id': 'cmp-alaber',
      'name': 'شركة ألابِر',
      'local_only': true,
      'is_active': true,
      'functional_currency': 'YER',
    },
  );
  store.put(
    type: 'company',
    id: 'cmp-novaclear',
    payload: {
      'id': 'cmp-novaclear',
      'name': 'شركة نوفاكلير',
      'local_only': true,
      'is_active': true,
      'functional_currency': 'YER',
    },
  );
  if (!withWarehouse) return;
  _seedLedger(store);
  store.put(
    type: 'warehouse',
    id: 'wh-main',
    payload: {
      'id': 'wh-main',
      'company_id': 'cmp-alaber',
      'company': 'cmp-alaber',
      'name': 'المستودع الرئيسي',
      'is_active': true,
      'active': true,
    },
  );
}

/// Stock posting requires exactly one active posting account per company for each
/// ChartRole the engine references, plus a balanced journal. Seeding them models
/// the real chart of accounts; the guard is untouched.
void _seedLedger(LocalEntityStore store, {String company = 'cmp-alaber'}) {
  seedDefaultChart(store, companyId: company, functionalCurrency: 'YER');
  // Dedicated analytic account for stock adjustments. LocalCostPolicy.eligible
  // demands: account_type expense, normal_balance debit, active, posting,
  // role == purpose ('stock_adjustment'), currency supported, unique code.
  store.put(
    type: 'ledger_account',
    id: '$company:5199',
    payload: {
      'id': '$company:5199',
      'company_id': company,
      '_company': company,
      'code': '5199',
      'name': 'تسوية المخزون',
      'role': 'stock_adjustment',
      'account_type': 'expense',
      'normal_balance': 'debit',
      'is_posting': true,
      'is_active': true,
      'currencies': 'YER',
    },
  );
  // Administrative mapping the policy requires: a positive revision, a named
  // approver and a reasoned justification (>=10 chars).
  store.put(
    type: 'company_accounting_policy',
    id: company,
    payload: {
      'id': company,
      'company_id': company,
      'stock_adjustment_account_id': '$company:5199',
      'cost_mapping_revision': 1,
      'cost_mappings_approved_by': 'owner-test',
      'cost_mappings_reason': 'اعتماد حساب تسوية المخزون للاختبار',
    },
  );
}

/// `save` refuses to post a stock adjustment unless the caller supplies the
/// audit evidence a real screen supplies: an actor, an operation id of at least
/// 16 characters, and the quantity the UI displayed (optimistic concurrency).
/// Supplying them is what production does; the guard is not relaxed.
CatalogSaveResult _saveWithEvidence(
  CatalogEngineRepository repo,
  CatalogEngineDraft draft, {
  int expected = 0,
  String? actorOverride,
  String? operationOverride,
}) => repo.save(
  draft,
  actor: actorOverride ?? 'owner-test',
  operationId: operationOverride ?? 'op-105-000000000001',
  expectedQuantity: expected,
  adjustmentReason: 'اختبار حفظ الكتالوج',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LocalEntityStore store;
  late CatalogEngineRepository repo;

  setUp(() {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    store = LocalEntityStore(db);
    _seedScope(store);
    repo = CatalogEngineRepository(store);
  });

  test('حفظ كامل: 100% + ظهور في المتجر + إمكانية السلة', () {
    final result = _saveWithEvidence(repo, _draft());
    // ignore: avoid_print
    print(
      'PERCENT=${result.percent} PERSISTED=${result.persisted} ID=${result.productId}',
    );
    expect(result.percent, 100);
    expect(result.persisted, isTrue);
    expect(result.stockPosted, isTrue);

    final rows = store.list('product');
    expect(rows.length, 1);
    final row = rows.single;
    // ignore: avoid_print
    print(
      'STORE_ROW price=${row['price_minor']} cost=${row['cost_price']} '
      'in_stock=${row['in_stock']} company=${row['company_id']} '
      'wh=${row['warehouse_id']} img=${row['image_url']}',
    );
    expect(row['price_minor'], 15000);
    expect(row['cost_price'], 9000);
    expect(row['in_stock'], isTrue);
    expect(row['company_id'], 'cmp-alaber');
    expect(row['warehouse_id'], 'wh-main');
    expect(row['image_url'], 'asset:assets/products/ALA-MCCM-001.jpg');

    expect(repo.products(companyId: 'cmp-alaber').length, 1);
    expect(
      repo.products(companyId: 'cmp-novaclear').length,
      0,
      reason: 'عزل الشركات',
    );

    expect(
      repo.canAddToCart(
        productId: result.productId,
        companyId: 'cmp-alaber',
        warehouseId: 'wh-main',
      ),
      isTrue,
    );
    expect(
      repo.canAddToCart(
        productId: result.productId,
        companyId: 'cmp-alaber',
        warehouseId: 'wh-other',
      ),
      isFalse,
    );
  });

  test('الدورة الكاملة: مستودع حقيقي → حفظ → ظهور في المتجر → زر السلة', () {
    final warehouses = repo.warehouses(companyId: 'cmp-alaber');
    // ignore: avoid_print
    print('WAREHOUSES=${warehouses.map((w) => w['id']).toList()}');
    expect(
      warehouses,
      isNotEmpty,
      reason: 'يُنشأ مستودع رئيسي كسجل في القاعدة',
    );
    final warehouseId = warehouses.first['id'].toString();
    expect(
      store.list('warehouse').length,
      1,
      reason: 'المستودع سجل لا قيمة في الكود',
    );

    final result = _saveWithEvidence(repo, _draft(warehouseId: warehouseId));
    expect(result.percent, 100);
    expect(result.persisted, isTrue);

    // 1) في الكتالوج
    final inCatalog = repo.products(
      companyId: 'cmp-alaber',
      warehouseId: warehouseId,
    );
    expect(inCatalog.length, 1);

    // 2) في المتجر — نفس السجل يُقرأ بنموذج المتجر
    final row = store.get('product', result.productId)!;
    final storeProduct = StoreProduct.fromJson(row);
    // ignore: avoid_print
    print(
      'STORE_VIEW name=${storeProduct.nameAr} price=${storeProduct.priceMinor} '
      'cur=${storeProduct.currency} inStock=${storeProduct.inStock}',
    );
    expect(storeProduct.nameAr, 'كوكيتل الشعر');
    expect(storeProduct.priceMinor, 15000);
    expect(storeProduct.currency, 'YER');
    expect(storeProduct.inStock, isTrue);
    expect(storeProduct.imageUrl, isNotNull);

    // 3) زر السلة متاح لأن المستودع يحمل كمية
    expect(
      repo.canAddToCart(
        productId: result.productId,
        companyId: 'cmp-alaber',
        warehouseId: warehouseId,
      ),
      isTrue,
    );

    // 4) عزل: الشركة الثانية لا ترى المنتج حتى بمستودعها
    expect(repo.warehouses(companyId: 'cmp-novaclear'), isEmpty);
    expect(
      repo.products(companyId: 'cmp-novaclear', warehouseId: warehouseId),
      isEmpty,
    );
  });

  test('البيع يخصم من المتاح ويُغلق زر السلة عند نفاد المخزون', () {
    final result = _saveWithEvidence(repo, _draft(stock: 2));
    final int before = repo.stock.availableQuantity(
      companyId: 'cmp-alaber',
      warehouseId: 'wh-main',
      productId: result.productId,
    );
    expect(before, 2);

    final posted = repo.stock.post(
      StockMove(
        id: 'sale-1',
        companyId: 'cmp-alaber',
        warehouseId: 'wh-main',
        productId: result.productId,
        kind: StockMoveKind.sale,
        quantity: 2,
        unitCost: 9000,
        currency: 'YER',
        at: DateTime(2026, 10, 28),
      ),
    );
    expect(posted, isTrue);

    final int after = repo.stock.availableQuantity(
      companyId: 'cmp-alaber',
      warehouseId: 'wh-main',
      productId: result.productId,
    );
    // ignore: avoid_print
    print('STOCK before=$before after=$after');
    expect(after, 0);
    expect(
      repo.canAddToCart(
        productId: result.productId,
        companyId: 'cmp-alaber',
        warehouseId: 'wh-main',
      ),
      isFalse,
      reason: 'لا سلة بلا كمية في المستودع المختار',
    );

    // قيد البيع: مدين تكلفة مبيعات / دائن مخزون
    final tb = repo.stock.trialBalance(companyId: 'cmp-alaber');
    expect(tb['5110'], 18000);
    expect(repo.stock.journalTotalDebit, repo.stock.journalTotalCredit);
  });

  test('بدون شركة أو مستودع: لا حفظ ويُذكر السبب بدل التوقف عند 70%', () {
    final r1 = _saveWithEvidence(repo, _draft(companyId: null));
    // ignore: avoid_print
    print(
      'NO_COMPANY percent=${r1.percent} '
      'blocked=${r1.blocking.map((e) => e.code).toList()} msg=${r1.message}',
    );
    expect(r1.persisted, isFalse);
    expect(r1.blocking.map((e) => e.code), contains('COMPANY_REQUIRED'));

    final r2 = _saveWithEvidence(repo, _draft(warehouseId: null));
    expect(r2.persisted, isFalse);
    expect(r2.blocking.map((e) => e.code), contains('WAREHOUSE_REQUIRED'));
    expect(store.list('product'), isEmpty);
  });

  test('الترحيل المحاسبي لحركة المخزون متوازن وغير قابل للتكرار', () {
    final result = _saveWithEvidence(repo, _draft());
    final moves = repo.stock.moves(productId: result.productId);
    expect(moves.length, 1);
    expect(moves.single.signedQty, 40);

    final tb = repo.stock.trialBalance(companyId: 'cmp-alaber');
    // ignore: avoid_print
    print(
      'TB=$tb DEBIT=${repo.stock.journalTotalDebit} CREDIT=${repo.stock.journalTotalCredit}',
    );
    expect(tb['1310'], 40 * 9000);
    expect(tb['5199'], -40 * 9000);
    expect(repo.stock.journalTotalDebit, repo.stock.journalTotalCredit);

    final again = repo.stock.postWithEntry(
      moves.single,
      moves.single.toEntry(payable: '5199'),
    );
    expect(again, isFalse, reason: 'الحركة نفسها لا تُرحَّل مرتين');
    expect(repo.stock.moves(productId: result.productId).length, 1);
  });

  test('التسعير: سعر البيع ≠ التكلفة والهامش صحيح', () {
    final p = pricingFor(_draft(sale: 15000, cost: 9000));
    // ignore: avoid_print
    print('EFFECTIVE=${p.effective.format()} MARGIN=${p.marginLabel}');
    expect(p.effective.amount, 15000);
    expect(p.marginAmount.amount, 6000);
    expect(p.marginBp, 4000);
    expect(p.sellsAtLoss, isFalse);

    final d = pricingFor(
      _draft(sale: 15000, cost: 9000).copyWith(discountBp: 1500),
    );
    expect(d.effective.amount, 12750);
    expect(d.marginAmount.amount, 3750);

    expect(
      storePrice(_draft()).amount,
      15000,
      reason: 'المتجر يعرض سعر البيع بلا مقابل عملة',
    );
  });

  test('لوحة الأرقام: الإجماليات والتوازن', () {
    final r = _saveWithEvidence(repo, _draft());
    expect(
      repo.stock.availableQuantity(
        companyId: 'cmp-alaber',
        warehouseId: 'wh-main',
        productId: r.productId,
      ),
      40,
    );
    final dash = repo.dashboard(companyId: 'cmp-alaber');
    // ignore: avoid_print
    print('DASH=$dash');
    expect(dash['total'], 1);
    expect(dash['balanced'], isTrue);
  });

  test('حارس النطاق: رفض صريح عند غياب صف الشركة (لا تجاوز، لا save)', () {
    final db2 = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    final bare = LocalEntityStore(db2);
    final bareRepo = CatalogEngineRepository(bare);
    expect(
      () => bareRepo.save(_draft()),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          'catalogue_local_company_required',
        ),
      ),
    );
    expect(bare.list('product'), isEmpty, reason: 'لا كتابة عند الرفض');
  });

  test('حارس النطاق: رفض المستودع التابع لشركة أخرى', () {
    final db2 = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    final other = LocalEntityStore(db2);
    _seedScope(other);
    other.put(
      type: 'warehouse',
      id: 'wh-foreign',
      payload: {
        'id': 'wh-foreign',
        'company_id': 'cmp-novaclear',
        'company': 'cmp-novaclear',
        'is_active': true,
        'active': true,
      },
    );
    final otherRepo = CatalogEngineRepository(other);
    expect(
      () => otherRepo.save(_draft(warehouseId: 'wh-foreign')),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          'catalogue_warehouse_scope_invalid',
        ),
      ),
    );
  });

  for (final account in ['missing', 'cmp-alaber:1310']) {
    test('رفض حساب تسوية غير صالح دون ترحيل جزئي: $account', () {
      final policy = store.get('company_accounting_policy', 'cmp-alaber')!;
      store.put(
        type: 'company_accounting_policy',
        id: 'cmp-alaber',
        payload: {...policy, 'stock_adjustment_account_id': account},
      );
      expect(
        () => _saveWithEvidence(repo, _draft()),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'reason',
            'dedicated_cost_account_requires_configuration',
          ),
        ),
      );
      expect(store.list('product'), isEmpty);
      expect(repo.stock.moves(), isEmpty);
      expect(repo.stock.trialBalance(companyId: 'cmp-alaber'), isEmpty);
    });
  }

  test('حارس النطاق: نجاح كامل عند اكتمال شركة ومستودع صحيحين', () {
    final result = _saveWithEvidence(repo, _draft());
    expect(result.persisted, isTrue);
    expect(store.list('product').single['company_id'], 'cmp-alaber');
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/accounting/default_chart_of_accounts.dart';
import 'package:app/features/accounting/local_sales_accounting.dart';
import 'package:app/features/catalog/engine/catalog_stock.dart';
import 'package:app/features/catalog/engine/catalog_engine_repository.dart';
import 'package:app/features/catalog/engine/catalog_engine_models.dart';

void main() {
  late LocalDatabase db;
  late LocalEntityStore store;
  late LocalSalesAccounting accounting;
  late Map<String, dynamic> order;
  setUp(() {
    db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    store = LocalEntityStore(db);
    for (final company in ['a', 'b']) {
      seedDefaultChart(store, companyId: company, functionalCurrency: 'YER');
      store.put(
        type: 'company',
        id: company,
        payload: {
          'id': company,
          'local_only': true,
          'functional_currency': 'YER',
        },
      );
    }
    accounting = LocalSalesAccounting(store);
    store.put(
      type: 'product',
      id: 'p',
      payload: {
        'id': 'p',
        'company_id': 'a',
        'warehouse_id': 'w',
        'stock': 10,
        'cost_price': 400,
      },
    );
    store.put(
      type: 'bank_account',
      id: 'a:bank',
      payload: {
        'id': 'bank',
        '_company': 'a',
        'is_active': true,
        'ledger_account_id': DefaultChart.idFor('a', ChartRole.bank1),
      },
    );
    order = {
      'id': 'o',
      'company_id': 'a',
      'warehouse_id': 'w',
      'customer_id': 'c',
      'currency': 'YER',
      'subtotal_minor': 2000,
      'delivery_fee_minor': 500,
      'total_minor': 2500,
      'items': [
        {'variantId': 'p', 'quantity': 2, 'unit_price_minor': 1000},
      ],
    };
  });
  tearDown(() => db.close());
  test('approval posts receivable, revenue and shipping once', () {
    accounting.issue(order);
    accounting.issue(order);
    final balance = StockBook(store).trialBalance(companyId: 'a');
    expect(balance[DefaultChart.codeReceivableGeneral], 2500);
    expect(balance[DefaultChart.codeRevenueStore], -2000);
    expect(balance[DefaultChart.codeRevenueShipping], -500);
    expect(balance.values.fold<int>(0, (a, b) => a + b), 0);
    expect(StockBook(store).trialBalance(companyId: 'b'), isEmpty);
  });
  test(
    'partial and full bank receipts use the linked ledger and are idempotent',
    () {
      accounting.issue(order);
      for (final operation in [('first', 1000), ('second', 1500)]) {
        accounting.collect(
          company: 'a',
          orderId: 'o',
          destinationId: 'bank',
          destinationType: 'bank_account',
          amount: operation.$2,
          operationId: operation.$1,
          actor: 'admin',
        );
        accounting.collect(
          company: 'a',
          orderId: 'o',
          destinationId: 'bank',
          destinationType: 'bank_account',
          amount: operation.$2,
          operationId: operation.$1,
          actor: 'admin',
        );
      }
      final invoice = accounting.invoice('a', 'o')!;
      expect(invoice['balance_minor'], 0);
      expect(invoice['payment_status'], 'paid');
      final balance = StockBook(store).trialBalance(companyId: 'a');
      expect(balance[DefaultChart.codeReceivableGeneral], 0);
      expect(balance[DefaultChart.codeFor(ChartRole.bank1)], 2500);
      expect(store.list('local_collection').length, 2);
    },
  );
  test(
    'overpayment, cross-company bank and idempotency mutation are rejected',
    () {
      accounting.issue(order);
      expect(
        () => accounting.collect(
          company: 'a',
          orderId: 'o',
          destinationId: 'bank',
          destinationType: 'bank_account',
          amount: 2501,
          operationId: 'bad',
          actor: 'admin',
        ),
        throwsStateError,
      );
      expect(
        () => accounting.collect(
          company: 'b',
          orderId: 'o',
          destinationId: 'bank',
          destinationType: 'bank_account',
          amount: 100,
          operationId: 'bad',
          actor: 'admin',
        ),
        throwsStateError,
      );
      accounting.collect(
        company: 'a',
        orderId: 'o',
        destinationId: 'bank',
        destinationType: 'bank_account',
        amount: 500,
        operationId: 'same',
        actor: 'admin',
      );
      expect(
        () => accounting.collect(
          company: 'a',
          orderId: 'o',
          destinationId: 'bank',
          destinationType: 'bank_account',
          amount: 600,
          operationId: 'same',
          actor: 'admin',
        ),
        throwsStateError,
      );
      expect(accounting.invoice('a', 'o')!['balance_minor'], 2000);
    },
  );
  test('shipping decrements real stock and posts cost exactly once', () {
    StockBook(store).post(
      StockMove(
        id: 'fixture-opening',
        companyId: 'a',
        warehouseId: 'w',
        productId: 'p',
        kind: StockMoveKind.receipt,
        quantity: 10,
        unitCost: 400,
        currency: 'YER',
        at: DateTime.utc(2026, 1, 1),
      ),
    );
    accounting.issue(order);
    accounting.ship(order);
    final book = StockBook(store);
    expect(
      book.availableQuantity(companyId: 'a', warehouseId: 'w', productId: 'p'),
      8,
    );
    expect(book.trialBalance(companyId: 'a')[DefaultChart.codeCogs], 800);
  });
  test('insufficient stock rejects shipment without partial stock moves', () {
    accounting.issue(order);
    order['items'] = [
      {'variantId': 'p', 'quantity': 11},
    ];
    expect(() => accounting.ship(order), throwsStateError);
    expect(store.list(StockBook.type), isEmpty);
  });
  test('cancel before collection reverses invoice debt and revenue', () {
    accounting.issue(order);
    accounting.cancel(order);
    accounting.cancel(order);
    expect(accounting.invoice('a', 'o')!['status'], 'void');
    expect(
      StockBook(store).trialBalance(companyId: 'a').values.every((v) => v == 0),
      isTrue,
    );
  });
  test(
    'nested database transaction rolls back queue and accounting together',
    () {
      expect(
        () => db.transaction(() {
          accounting.issue(order);
          store.putAndQueue(
            type: 'order',
            id: 'new',
            payload: {'id': 'new'},
            operationId: 'new-op',
            requestHash: 'new-hash',
            operation: 'create',
          );
          throw StateError('rollback');
        }),
        throwsStateError,
      );
      expect(accounting.invoice('a', 'o'), isNull);
      expect(store.get('order', 'new'), isNull);
      expect(store.list(StockBook.journalType), isEmpty);
      expect(db.pendingSyncOperations(), isEmpty);
    },
  );
  test('paid invoice cannot be cancelled without refund', () {
    accounting.issue(order);
    accounting.collect(
      company: 'a',
      orderId: 'o',
      destinationId: '',
      destinationType: 'cash',
      amount: 100,
      operationId: 'cash',
      actor: 'admin',
    );
    expect(() => accounting.cancel(order), throwsStateError);
  });
  test('catalog edits preserve imported opening and reconcile only the stock difference', () {
    final repo = CatalogEngineRepository(store);
    final draft = CatalogEngineDraft(
      id: 'p',
      sku: 'p',
      nameAr: 'اختبار',
      companyId: 'a',
      warehouseId: 'w',
      salePrice: 1000,
      costPrice: 400,
      stockQty: 12,
      images: [
        const CatalogEngineImage(
          id: 'i',
          reference: 'https://example.test/image.jpg',
          isPrimary: true,
        ),
      ],
      videoUrl: 'https://example.test/video.mp4',
      attributes: {'custom': 'retained'},
    );
    store.put(
      type: 'warehouse',
      id: 'w',
      payload: {'id': 'w', 'company_id': 'a'},
    );
    store.put(
      type: 'warehouse',
      id: 'wb',
      payload: {'id': 'wb', 'company_id': 'b'},
    );
    store.put(
      type: 'ledger_account',
      id: 'a:stock-count',
      payload: {
        'id': 'a:stock-count',
        '_company': 'a',
        'code': '5353',
        'role': 'stock_adjustment',
        'account_type': 'expense',
        'normal_balance': 'debit',
        'currencies': 'YER',
        'is_posting': true,
        'is_active': true,
      },
    );
    store.put(
      type: 'company_accounting_policy',
      id: 'a',
      payload: {
        'stock_adjustment_account_id': 'a:stock-count',
        'cost_mapping_revision': 1,
        'cost_mappings_approved_by': 'owner',
        'cost_mappings_reason': 'Approved inventory count mapping',
      },
    );
    repo.stock.post(
      StockMove(
        id: 'catalog-opening',
        companyId: 'a',
        warehouseId: 'w',
        productId: 'p',
        kind: StockMoveKind.receipt,
        quantity: 12,
        unitCost: 400,
        currency: 'YER',
        at: DateTime.utc(2026, 1, 1),
      ),
    );
    expect(
      repo.stock.availableQuantity(
        companyId: 'a',
        warehouseId: 'w',
        productId: 'p',
      ),
      12,
    );
    expect(
      repo
          .save(
            draft.copyWith(stockQty: 7),
            actor: 'owner',
            operationId: 'fixture-stock-count',
            adjustmentReason: 'Count verified',
            expectedQuantity: 12,
          )
          .persisted,
      isTrue,
    );
    expect(
      repo.stock.availableQuantity(
        companyId: 'a',
        warehouseId: 'w',
        productId: 'p',
      ),
      7,
    );
    final count = repo.stock.moves(companyId: 'a', productId: 'p').length;
    repo.save(draft.copyWith(stockQty: 7));
    expect(repo.stock.moves(companyId: 'a', productId: 'p').length, count);
    final loaded = repo.byId('p')!;
    expect(loaded.videoUrl, draft.videoUrl);
    expect(loaded.attributes, {'custom': 'retained'});
    expect(
      repo.save(draft.copyWith(companyId: 'b', warehouseId: 'wb')).persisted,
      isFalse,
    );
  });
  test('catalog rejects unsafe videos and negative quantities', () {
    final draft = CatalogEngineDraft(
      companyId: 'a',
      warehouseId: 'w',
      sku: 'p',
      nameAr: 'منتج',
      salePrice: 1000,
      stockQty: -1,
      videoUrl: 'javascript:alert(1)',
    );
    final codes = validateEngineDraft(draft).map((i) => i.code);
    expect(codes, contains('VIDEO_URL_INVALID'));
    expect(codes, contains('STOCK_NEGATIVE'));
  });
}

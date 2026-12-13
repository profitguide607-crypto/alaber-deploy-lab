import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/accounting/collection_agents.dart';
import 'package:app/features/accounting/default_chart_of_accounts.dart';
import 'package:app/features/accounting/local_sales_accounting.dart';
import 'package:app/features/catalog/engine/catalog_stock.dart';

void main() {
  late LocalDatabase db;
  late LocalEntityStore store;
  late LocalSalesAccounting accounting;
  late Map<String, dynamic> order;
  final delivered = DateTime.utc(2026, 10, 29, 12);
  setUp(() {
    db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    store = LocalEntityStore(db);
    seedDefaultChart(store, companyId: 'a', functionalCurrency: 'YER');
    seedDefaultChart(store, companyId: 'b', functionalCurrency: 'YER');
    AgentAccounts.seed(store, 'a');
    store.put(
      type: 'company',
      id: 'a',
      payload: {'id': 'a', 'local_only': true},
    );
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
        at: delivered.subtract(const Duration(days: 1)),
      ),
    );
    order = {
      'id': 'o',
      'company_id': 'a',
      'warehouse_id': 'w',
      'customer_id': 'c',
      'status': 'delivered',
      'payment_method': 'cod',
      'driver_account': 'driver_1',
      'collector_account': 'collector_1',
      'currency': 'YER',
      'delivered_at': delivered.toIso8601String(),
      'subtotal_minor': 2000,
      'delivery_fee_minor': 500,
      'total_minor': 2500,
      'items': [
        {'variantId': 'p', 'quantity': 2, 'unit_price_minor': 1000},
      ],
    };
    store.put(type: 'order', id: 'o', payload: order);
    accounting.issue(order);
    accounting.ship(order);
  });
  tearDown(() => db.close());
  Map<String, dynamic> custody({
    DateTime? at,
    String role = 'driver_1',
    bool override = false,
    String reason = '',
  }) => accounting.assumeCodCustody(
    company: 'a',
    orderId: 'o',
    guarantorRole: role,
    actor: 'owner',
    at: at,
    managementOverride: override,
    reason: reason,
  );
  Map<String, dynamic> request({
    String id = 'r',
    int qty = 1,
    bool delivery = false,
  }) => accounting.requestSalesReturn(
    company: 'a',
    orderId: 'o',
    operationId: id,
    quantities: {'p': qty},
    reason: 'مرتجع بموافقة العميل',
    actor: 'owner',
    refundDelivery: delivery,
  );
  void receive({String id = 'r', String warehouse = 'w'}) {
    if (store.get('sales_return', 'a:$id')?['status'] == 'awaiting_warehouse') {
      accounting.inspectSalesReturn(
        company: 'a',
        returnId: id,
        warehouseId: warehouse,
        conditions: {'p': 'saleable'},
        note: 'Fixture inspection completed',
        actor: 'warehouse',
      );
    }
    accounting.receiveSalesReturn(
      company: 'a',
      returnId: id,
      warehouseId: warehouse,
      actor: 'warehouse',
    );
  }

  void collect(int amount, {String id = 'payment'}) => accounting.collect(
    company: 'a',
    orderId: 'o',
    destinationId: '',
    destinationType: 'cash',
    amount: amount,
    operationId: id,
    actor: 'cashier',
  );
  void balanced() {
    for (final entry in store.list(StockBook.journalType)) {
      expect(
        entry['total_debit'],
        entry['total_credit'],
        reason: '${entry['id']}',
      );
    }
    final trial = StockBook(store).trialBalance(companyId: 'a');
    expect(trial.values.fold<int>(0, (a, b) => a + b), 0);
    expect(StockBook(store).trialBalance(companyId: 'b'), isEmpty);
  }

  test('COD custody enforces 24 hours, assignment, override reason and idempotency', () {
    expect(
      () => custody(at: delivered.add(const Duration(hours: 23))),
      throwsStateError,
    );
    expect(
      () => custody(
        at: delivered.add(const Duration(hours: 23)),
        override: true,
        reason: 'قصير',
      ),
      throwsStateError,
    );
    expect(
      () => custody(
        at: delivered.add(const Duration(hours: 25)),
        role: 'driver_2',
      ),
      throwsStateError,
    );
    final at = delivered.add(const Duration(hours: 24));
    custody(at: at);
    custody(at: at);
    expect(store.list('cod_custody'), hasLength(1));
    expect(accounting.invoice('a', 'o')!['paid_minor'], 0);
    expect(accounting.invoice('a', 'o')!['balance_minor'], 2500);
    final trial = StockBook(store).trialBalance(companyId: 'a');
    expect(trial['1191'], 2500);
    expect(trial[DefaultChart.codeReceivableGeneral], 0);
    expect(() => custody(at: at, role: 'collector_1'), throwsStateError);
    balanced();
  });
  test(
    'approved early custody records its reason without claiming a cash payment',
    () {
      final row = custody(
        at: delivered.add(const Duration(hours: 1)),
        override: true,
        reason: 'قرار إدارة موثق للتحصيل المبكر',
      );
      expect(row['override'], true);
      expect(accounting.invoice('a', 'o')!['payment_status'], isNot('paid'));
      balanced();
    },
  );
  test(
    'cash collection settles guarantor custody rather than receivables twice',
    () {
      custody(at: delivered.add(const Duration(hours: 25)));
      collect(1000);
      collect(1500, id: 'second');
      final invoice = accounting.invoice('a', 'o')!;
      expect(invoice['balance_minor'], 0);
      expect(invoice['custody_outstanding_minor'], 0);
      final trial = StockBook(store).trialBalance(companyId: 'a');
      expect(trial['1191'], 0);
      expect(trial[DefaultChart.codeReceivableGeneral], 0);
      expect(trial[DefaultChart.codeFor(ChartRole.cashDrawer)], 2500);
      balanced();
    },
  );
  test('returns wait for warehouse, reverse COGS not supplier, and do not duplicate', () {
    request();
    request();
    expect(
      StockBook(store)
          .availableQuantity(companyId: 'a', warehouseId: 'w', productId: 'p'),
      8,
    );
    expect(accounting.invoice('a', 'o')!['balance_minor'], 2500);
    expect(() => receive(warehouse: 'other'), throwsStateError);
    receive();
    receive();
    expect(
      StockBook(store)
          .availableQuantity(companyId: 'a', warehouseId: 'w', productId: 'p'),
      9,
    );
    final invoice = accounting.invoice('a', 'o')!;
    expect(invoice['balance_minor'], 1500);
    final trial = StockBook(store).trialBalance(companyId: 'a');
    expect(trial[DefaultChart.codeCogs], 400);
    expect(trial[DefaultChart.codeSupplier1], -4000);
    expect(trial[DefaultChart.codeFor(ChartRole.salesReturns)], 1000);
    balanced();
  });
  test(
    'full custody return relieves guarantor debt, shipping and original costs',
    () {
      custody(at: delivered.add(const Duration(hours: 25)));
      request(qty: 2, delivery: true);
      receive();
      expect(accounting.invoice('a', 'o')!['balance_minor'], 0);
      expect(accounting.invoice('a', 'o')!['custody_outstanding_minor'], 0);
      final trial = StockBook(store).trialBalance(companyId: 'a');
      expect(trial['1191'], 0);
      expect(trial[DefaultChart.codeCogs], 0);
      expect(trial[DefaultChart.codeRevenueShipping], 0);
      expect(
        StockBook(
          store,
        ).availableQuantity(companyId: 'a', warehouseId: 'w', productId: 'p'),
        10,
      );
      balanced();
    },
  );
  test('paid return creates credit and refund consumes it once in original currency', () {
    collect(2500);
    request(qty: 2, delivery: true);
    receive();
    expect(accounting.invoice('a', 'o')!['customer_credit_minor'], 2500);
    const requestId = 'refund-fixture-001';
    Map<String, dynamic> reserve(int amount) => accounting.reserveRefund(
      company: 'a',
      orderId: 'o',
      key: requestId,
      input: {
        'assetAccountId': DefaultChart.idFor('a', ChartRole.cashDrawer),
        'amountMinor': amount,
        'reason': 'Reviewed cash return',
      },
      actor: 'cashier',
    );
    Map<String, dynamic> record(String actor) => accounting.refundEvent(
      company: 'a',
      orderId: 'o',
      requestId: requestId,
      key: 'refund-event-0001',
      input: {
        'kind': 'posted',
        'note': 'Cash refund receipt checked',
        'confirmedExecuted': true,
        'evidenceReference': 'RCPT-001',
      },
      actor: actor,
    );
    expect(reserve(2500)['currency'], 'YER');
    expect(reserve(2500)['id'], requestId);
    expect(() => record('cashier'), throwsStateError);
    expect(accounting.invoice('a', 'o')!['customer_credit_minor'], 2500);
    expect(record('reviewer')['kind'], 'posted');
    expect(record('reviewer')['kind'], 'posted');
    expect(accounting.invoice('a', 'o')!['customer_credit_minor'], 0);
    expect(accounting.invoice('a', 'o')!['refunded_minor'], 2500);
    expect(() => reserve(2400), throwsStateError);
    final trial = StockBook(store).trialBalance(companyId: 'a');
    expect(trial[DefaultChart.codeFor(ChartRole.customerCredits)], 0);
    expect(trial[DefaultChart.codeFor(ChartRole.cashDrawer)], 0);
    balanced();
  });
  test('pending quantities reserve returns and reject inflated or mutated requests', () {
    request(qty: 1);
    expect(() => request(qty: 2), throwsStateError);
    expect(() => request(id: 'other', qty: 2), throwsStateError);
    expect(() => request(id: 'delivery', qty: 0), throwsStateError);
    expect(
      () => request(id: 'partial-shipping', qty: 1, delivery: true),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          'sales_return_pending_review',
        ),
      ),
    );
    expect(() => request(id: 'overflow', qty: 1), throwsStateError);
  });
  test(
    'posting failure rolls back warehouse stock and return status together',
    () {
      request();
      final ledger = store.get(
        'ledger_account',
        DefaultChart.idFor('a', ChartRole.cogs),
      )!;
      store.put(
        type: 'ledger_account',
        id: DefaultChart.idFor('a', ChartRole.cogs),
        payload: {...ledger, 'is_active': false},
      );
      expect(() => receive(), throwsStateError);
      expect(store.get('sales_return', 'a:r')!['status'], 'awaiting_warehouse');
      expect(accounting.invoice('a', 'o')!['balance_minor'], 2500);
      expect(
        StockBook(
          store,
        ).availableQuantity(companyId: 'a', warehouseId: 'w', productId: 'p'),
        8,
      );
      expect(store.get(StockBook.journalType, 'return:a:r'), isNull);
    },
  );
  test('shipped invoice cancellation must use warehouse returns', () {
    expect(() => accounting.cancel(order), throwsStateError);
    expect(accounting.invoice('a', 'o')!['status'], 'issued');
  });
  test(
    'local return does not enqueue an unsupported server accounting operation',
    () {
      request();
      receive();
      expect(db.pendingSyncOperations(), isEmpty);
      expect(store.get('order', 'o')!['balance_minor'], 1500);
    },
  );
}

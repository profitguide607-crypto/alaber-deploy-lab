import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/accounting/collection_agents.dart';
import 'package:app/features/accounting/default_chart_of_accounts.dart';
import 'package:app/features/accounting/local_sales_accounting.dart';
import 'package:app/features/accounting/receipt_voucher.dart';
import 'package:app/features/catalog/engine/catalog_stock.dart';
import 'package:app/features/orders/order_routing.dart';
import 'package:app/features/shipping/delivery_categories.dart';

void main() {
  late LocalDatabase db;
  late LocalEntityStore store;
  late LocalSalesAccounting accounting;
  const company = 'a';

  setUp(() {
    db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    store = LocalEntityStore(db);
    seedDefaultChart(store, companyId: company);
    store.put(
      type: 'currency',
      id: 'YER',
      payload: {'code': 'YER', 'minor_unit': 0},
    );
    accounting = LocalSalesAccounting(store);
    store.put(
      type: 'product',
      id: 'p',
      payload: {
        'id': 'p',
        'company_id': company,
        'warehouse_id': 'w',
        'stock': 10,
        'cost_price': 400,
      },
    );
    store.put(
      type: 'bank_account',
      id: '$company:bank',
      payload: {
        'id': 'bank',
        '_company': company,
        'is_active': true,
        'ledger_account_id': DefaultChart.idFor(company, ChartRole.bank1),
      },
    );
  });
  tearDown(() => db.close());

  Map<String, dynamic> order({String currency = 'YER'}) => <String, dynamic>{
    'id': 'o',
    'company_id': company,
    'warehouse_id': 'w',
    'customer_id': 'c',
    'currency': currency,
    'subtotal_minor': 2000,
    'delivery_fee_minor': 500,
    'total_minor': 2500,
    'items': [
      {'variantId': 'p', 'quantity': 2, 'unit_price_minor': 1000},
    ],
  };

  test('agent accounts seed once and are never duplicated', () {
    final first = AgentAccounts.seed(store, company);
    expect(first, 9, reason: 'مجموعتان + 3 محصلين + 4 موصلين');
    final second = AgentAccounts.seed(store, company);
    expect(second, 0);
    final roles = store
        .list('ledger_account')
        .where((r) => (r['_company'] ?? r['company_id']) == company)
        .map((r) => '${r['role']}')
        .where((r) => AgentAccounts.isAgentRole(r))
        .toList();
    expect(roles.toSet().length, roles.length);
    expect(roles.length, 7);
    final collectors = AgentAccounts.accounts(store, company, 'collector_');
    expect(collectors.length, 3);
    expect(collectors.first['name_ar'], 'محصل رقم 1');
    expect(
      store.get('ledger_account', '$company:1181')!['role'],
      'collector_1',
    );
    expect(
      store.get('ledger_account', '$company:1182')!['role'],
      'collector_2',
    );
  });

  test('renamed agent account keeps its name on reseed', () {
    AgentAccounts.seed(store, company);
    final row = store.get('ledger_account', '$company:1181')!;
    store.put(
      type: 'ledger_account',
      id: '$company:1181',
      payload: {...row, 'name_ar': 'محصل المنطقة الشرقية'},
    );
    expect(AgentAccounts.seed(store, company), 0);
    expect(
      store.get('ledger_account', '$company:1181')!['name_ar'],
      'محصل المنطقة الشرقية',
    );
  });

  test('receipt voucher posts a balanced entry to the chosen destination', () {
    final service = ReceiptVoucherService(store);
    final row = service.post(
      company: company,
      operationId: 'op-1',
      amountMinor: 3500,
      currency: 'YER',
      at: DateTime.utc(2026, 10, 31, 9, 30),
      actor: 'admin',
      destinationRole: ChartRole.bank1,
      payerName: 'أحمد',
      reference: 'TRX-9',
    );
    expect(row['amount_minor'], 3500);
    expect(RegExp(r'^\d+$').hasMatch('${row['voucher_number']}'), isTrue);
    final entry = store.get(StockBook.journalType, 'voucher:$company:op-1')!;
    expect(entry['total_debit'], entry['total_credit']);
    expect(entry['total_debit'], 3500);
    expect('${entry['memo']}', contains('أحمد'));
    expect('${entry['memo']}', contains('TRX-9'));
    final balance = StockBook(store).trialBalance(companyId: company);
    expect(balance[DefaultChart.codeFor(ChartRole.bank1)], 3500);
    expect(balance[DefaultChart.codeFor(ChartRole.customerCredits)], -3500);
    expect(balance[DefaultChart.codeReceivableGeneral] ?? 0, 0);
    expect(balance.values.fold<int>(0, (sum, value) => sum + value), 0);
  });

  test('receipt voucher is idempotent and rejects zero amount', () {
    final service = ReceiptVoucherService(store);
    final first = service.post(
      company: company,
      operationId: 'op-2',
      amountMinor: 100,
      currency: 'YER',
      at: DateTime.utc(2026, 10, 31),
      actor: 'admin',
    );
    final second = service.post(
      company: company,
      operationId: 'op-2',
      amountMinor: 100,
      currency: 'YER',
      at: DateTime.utc(2026, 10, 31),
      actor: 'admin',
    );
    expect(second['voucher_number'], first['voucher_number']);
    expect(service.list(company).length, 1);
    expect(
      () => service.post(
        company: company,
        operationId: 'op-3',
        amountMinor: 0,
        currency: 'YER',
        at: DateTime.utc(2026, 10, 31),
        actor: 'admin',
      ),
      throwsStateError,
    );
  });

  test(
    'collection routes to cash account without converting the invoice currency',
    () {
      final o = order(currency: 'USD');
      accounting.issue(o);
      store.put(type: 'order', id: 'o', payload: {...o, 'status': 'delivered'});
      OrderRouting.assign(store, company, 'o', cashRole: ChartRole.bank1);
      accounting.collect(
        company: company,
        orderId: 'o',
        destinationId: '',
        destinationType: 'cash',
        amount: 2500,
        operationId: 'cash-route',
        actor: 'admin',
      );
      final invoice = accounting.invoice(company, 'o')!;
      expect(invoice['currency'], 'USD');
      expect(invoice['balance_minor'], 0);
      final balance = StockBook(store).trialBalance(companyId: company);
      expect(balance[DefaultChart.codeFor(ChartRole.bank1)], 2500);
      expect(balance[DefaultChart.codeCashDrawer], isNull);
    },
  );

  test('foreign currency invoice accepts a bank receipt without mid-posting conversion', () {
    final o = order(currency: 'USD');
    accounting.issue(o);
    accounting.collect(
      company: company,
      orderId: 'o',
      destinationId: 'bank',
      destinationType: 'bank_account',
      amount: 2500,
      operationId: 'usd-bank',
      actor: 'admin',
    );
    final entry = store.get(
      StockBook.journalType,
      'payment:$company:usd-bank',
    )!;
    expect(entry['currency'], 'USD');
    expect(entry['total_debit'], 2500);
    expect(entry['total_credit'], 2500);
  });

  test('invoice hold blocks collection until released', () {
    final o = order();
    accounting.issue(o);
    OrderRouting.hold(
      store,
      company,
      'o',
      hold: true,
      reason: 'بانتظار التحصيل',
    );
    expect(
      OrderRouting.isHeld(store.get('local_sales_invoice', '$company:o')),
      isTrue,
    );
    expect(
      () => accounting.collect(
        company: company,
        orderId: 'o',
        destinationId: '',
        destinationType: 'cash',
        amount: 500,
        operationId: 'blocked-hold',
        actor: 'admin',
      ),
      throwsStateError,
    );
    expect(store.list('local_collection'), isEmpty);
    expect(accounting.invoice(company, 'o')!['balance_minor'], 2500);
    OrderRouting.hold(store, company, 'o', hold: false);
    expect(
      OrderRouting.isHeld(store.get('local_sales_invoice', '$company:o')),
      isFalse,
    );
    accounting.collect(
      company: company,
      orderId: 'o',
      destinationId: '',
      destinationType: 'cash',
      amount: 500,
      operationId: 'after-release',
      actor: 'admin',
    );
    expect(accounting.invoice(company, 'o')!['balance_minor'], 2000);
  });

  test('routing rejects a non-posting or unknown account role', () {
    AgentAccounts.seed(store, company);
    store.put(type: 'order', id: 'o', payload: order());
    expect(
      () => OrderRouting.assign(store, company, 'o', collectorRole: 'nope'),
      throwsStateError,
    );
    expect(
      () => OrderRouting.assign(store, company, 'o', cashRole: 'revenue_store'),
      throwsStateError,
    );
    expect(
      () => OrderRouting.assign(store, company, 'o', cashRole: 'collector_1'),
      throwsStateError,
    );
    OrderRouting.assign(store, company, 'o', collectorRole: 'collector_1');
    expect(store.get('order', 'o')!['collector_account'], 'collector_1');
  });

  test('delivery categories are admin-created and archived not deleted', () {
    expect(DeliveryCategories.list(store, company), isEmpty);
    for (var i = 1; i <= 4; i++) {
      DeliveryCategories.upsert(
        store,
        company,
        nameAr: 'Category $i',
        feeMinor: i * 500,
        currency: 'YER',
      );
    }
    final list = DeliveryCategories.list(store, company);
    expect(list.length, 4);
    expect(list.first.feeMinor, 500);
    DeliveryCategories.upsert(
      store,
      company,
      id: list.first.id,
      nameAr: 'داخل المدينة',
      feeMinor: 750,
      currency: 'YER',
    );
    final edited = DeliveryCategories.list(store, company).first;
    expect(edited.nameAr, 'داخل المدينة');
    expect(edited.feeMinor, 750);
    DeliveryCategories.archive(store, company, edited.id);
    expect(DeliveryCategories.list(store, company).length, 4);
    expect(DeliveryCategories.list(store, company, onlyActive: true).length, 3);
    expect(
      () => DeliveryCategories.upsert(
        store,
        company,
        nameAr: '  ',
        feeMinor: 100,
        currency: 'YER',
      ),
      throwsStateError,
    );
  });

  test('journal reader derives a readable description from the operation', () {
    final o = order();
    accounting.issue(o);
    final entries = JournalReader.entries(store, company);
    expect(entries, isNotEmpty);
    final description = JournalReader.describe(entries.first);
    expect(description, contains('فاتورة بيع'));
    expect(JournalReader.kindOf(entries.first), 'sale');
  });
}

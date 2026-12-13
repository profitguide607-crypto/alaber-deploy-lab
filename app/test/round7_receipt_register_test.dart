import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/accounting/default_chart_of_accounts.dart';
import 'package:app/features/accounting/local_sales_accounting.dart';
import 'package:app/features/accounting/receipt_register.dart';
import 'package:app/features/accounting/receipt_voucher.dart';
import 'package:app/features/catalog/engine/catalog_stock.dart';

void main() {
  late LocalDatabase db;
  late LocalEntityStore store;
  late LocalSalesAccounting sales;
  final at = DateTime.utc(2026, 11, 1);
  setUp(() {
    db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    store = LocalEntityStore(db);
    for (final company in ['a', 'b']) {
      seedDefaultChart(store, companyId: company);
    }
    store.put(
      type: 'currency',
      id: 'YER',
      payload: {'code': 'YER', 'minor_unit': 0},
    );
    sales = LocalSalesAccounting(store);
    for (final id in ['one', 'two']) {
      final order = {
        'id': id,
        'company_id': 'a',
        'currency': 'YER',
        'status': 'approved',
        'customer_id': 'customer',
        'subtotal_minor': 2000,
        'delivery_fee_minor': 0,
        'total_minor': 2000,
        'items': [
          {'variantId': 'p', 'quantity': 2, 'unit_price_minor': 1000},
        ],
      };
      store.put(type: 'order', id: id, payload: order);
      sales.issue(order);
    }
  });
  tearDown(() => db.close());
  Map<String, dynamic> manual(
    String op, {
    String company = 'a',
    String counterpart = ChartRole.customerCredits,
  }) => ReceiptVoucherService(store).post(
    company: company,
    operationId: op,
    amountMinor: 500,
    currency: 'YER',
    at: at,
    actor: 'owner',
    counterpartyRole: counterpart,
  );
  Map<String, dynamic> collect(
    String op, {
    String invoice = 'one',
    int amount = 500,
  }) => sales.collect(
    company: 'a',
    orderId: invoice,
    destinationId: '',
    destinationType: 'cash',
    amount: amount,
    operationId: op,
    actor: 'cashier',
  );

  test('administrative and invoice receipt share one sequence but never double post cash', () {
    final m = manual('m');
    final c = collect('c');
    final next = manual('m2');
    expect(m['source'], 'administrative');
    expect(m['voucher_number'], '1');
    expect(c['voucher_number'], '2');
    expect(next['voucher_number'], '3');
    final vouchers = ReceiptVoucherService(store).list('a');
    expect(vouchers, hasLength(3));
    final linked = vouchers.singleWhere((r) => r['source'] == 'invoice');
    expect(linked['invoice_id'], 'one');
    expect(linked['journal_id'], 'payment:a:c');
    expect(linked['settlement_status'], 'allocated');
    expect(sales.invoice('a', 'one')!['balance_minor'], 1500);
    expect(sales.invoice('a', 'two')!['balance_minor'], 2000);
    expect(
      StockBook(store).trialBalance(companyId: 'a')[DefaultChart.codeFor(
        ChartRole.cashDrawer,
      )],
      1500,
    );
    expect(
      store.list(StockBook.journalType),
      hasLength(5),
    ); // two sales + three receipts
  });
  test(
    'administrative default is customer credit and cannot reduce an invoice',
    () {
      manual('m');
      final trial = StockBook(store).trialBalance(companyId: 'a');
      expect(trial[DefaultChart.codeReceivableGeneral], 4000);
      expect(trial[DefaultChart.codeFor(ChartRole.customerCredits)], -500);
      expect(sales.invoice('a', 'one')!['balance_minor'], 2000);
    },
  );
  test('explicit administrative counterpart retains same ledger guard and balanced journal', () {
    final row = manual('m', counterpart: ChartRole.receivableGeneral);
    expect(row['counterparty_role'], ChartRole.receivableGeneral);
    expect(sales.invoice('a', 'one')!['paid_minor'], 0);
    final journal = store.get(StockBook.journalType, '${row['journal_id']}')!;
    expect(journal['total_debit'], journal['total_credit']);
    expect(
      () => manual('invalid', counterpart: ChartRole.cashDrawer),
      throwsStateError,
    );
  });
  test(
    'retries preserve receipt number, journal count and selected invoice',
    () {
      final first = collect('c');
      final second = collect('c');
      manual('m');
      manual('m');
      expect(first['voucher_number'], second['voucher_number']);
      expect(ReceiptVoucherService(store).list('a'), hasLength(2));
      expect(store.get('receipt_sequence', 'a:2026')!['value'], 2);
      expect(() => collect('c', invoice: 'two'), throwsStateError);
      expect(() => collect('c', amount: 501), throwsStateError);
      expect(
        () => manual('m', counterpart: ChartRole.receivableGeneral),
        throwsStateError,
      );
    },
  );
  test('sequence allocation rolls back if posting fails, and remains isolated by company', () {
    final code = DefaultChart.idFor('a', ChartRole.customerCredits);
    final old = store.get('ledger_account', code)!;
    store.put(
      type: 'ledger_account',
      id: code,
      payload: {...old, 'is_active': false},
    );
    expect(() => manual('bad'), throwsStateError);
    expect(store.get('receipt_sequence', 'a:2026'), isNull);
    expect(store.get(StockBook.journalType, 'voucher:a:bad'), isNull);
    expect(manual('b', company: 'b')['voucher_number'], '1');
    store.put(type: 'ledger_account', id: code, payload: old);
    expect(manual('good')['voucher_number'], '1');
  });
  test('register refuses a journal from another company or wrong value', () {
    manual('m');
    expect(
      () => ReceiptRegister(store).record(
        company: 'b',
        operationId: 'attack',
        journalId: 'voucher:a:m',
        source: 'invoice',
        data: {'currency': 'YER', 'amount_minor': 500},
        at: at,
      ),
      throwsStateError,
    );
    expect(store.get('receipt_sequence', 'b:2026'), isNull);
  });
  test('known numbered receipts are scanned on upgrade without renumbering legacy data', () {
    store.put(
      type: 'receipt_voucher',
      id: 'a:historic',
      payload: {'company_id': 'a', 'voucher_number': 'RV-2026-000019'},
    );
    expect(manual('new')['voucher_number'], '20');
    expect(
      store.get('receipt_voucher', 'a:historic')!['voucher_number'],
      'RV-2026-000019',
    );
  });
}

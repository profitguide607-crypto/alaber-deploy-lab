import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/accounting/default_chart_of_accounts.dart';
import 'package:app/features/catalog/engine/catalog_stock.dart';
import 'package:app/features/accounting/local_journal.dart';
import 'package:app/features/accounting/local_sales_accounting.dart';
import 'package:app/features/accounting/payment_voucher.dart';
import 'package:app/features/accounting/receipt_voucher.dart';
import 'package:app/features/reports/journal_reconciliation.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LocalDatabase db;
  late LocalEntityStore store;

  setUp(() async {
    db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    store = LocalEntityStore(db);
    store.put(type: 'company', id: 'a', payload: {'id': 'a', 'local_only': true});
    store.put(
      type: 'currency',
      id: 'YER',
      payload: {'code': 'YER', 'minor_unit': 0},
    );
    seedDefaultChart(store, companyId: 'a');
  });

  Map<String, Map<String, dynamic>> accounts() => {
    for (final r in store
        .list('ledger_account')
        .where(
          (r) =>
              r['_company'] == 'a' &&
              (r['is_posting'] == 1 || r['is_posting'] == true),
        ))
      '${r['code']}': r,
  };

  test('مطابقة القيود المرحّلة: قبض + صرف + قيد يدوي → مدين = دائن لكل حساب', () {
    // سند قبض 5000: مدين الصندوق / دائن ذمم العملاء
    ReceiptVoucherService(store).post(
      company: 'a',
      operationId: 'rv-1',
      amountMinor: 5000,
      currency: 'YER',
      at: DateTime.utc(2026, 12, 6),
      actor: 'owner',
      payerName: 'عميل مطابقة',
    );
    // سند صرف 3000: مدين المستفيد / دائن الصندوق
    final payees = PaymentVoucherService(store).payeeAccounts('a', 'YER');
    PaymentVoucherService(store).post(
      company: 'a',
      operationId: 'pv-1',
      amountMinor: 3000,
      currency: 'YER',
      at: DateTime.utc(2026, 12, 6),
      actor: 'owner',
      payeeName: 'مورد مطابقة',
      counterpartyAccountCode: '${payees.first['code']}',
    );
    // قيد يدوي متوازن 2000: مدين المصروف / دائن الصندوق
    final cash = store
        .list('ledger_account')
        .firstWhere((r) => r['_company'] == 'a' && r['role'] == ChartRole.cashDrawer);
    final expense = store
        .list('ledger_account')
        .firstWhere(
          (r) =>
              r['_company'] == 'a' &&
              (r['is_posting'] == 1 || r['is_posting'] == true) &&
              '${r['code']}' != '${cash['code']}' &&
              '${payees.first['code']}' != '${r['code']}',
        );
    LocalSalesAccounting(store).post(
      JournalEntry(
        id: 'mj:a:mj-test-1',
        companyId: 'a',
        currency: 'YER',
        memo: 'قيد مطابقة',
        bookedAt: DateTime.utc(2026, 12, 6),
        lines: [
          JournalLine(account: '${expense['code']}', debit: 2000),
          JournalLine(account: '${cash['code']}', credit: 2000),
        ],
      ),
    );

    final entries = store.list(StockBook.journalType);
    final result = JournalLedgerReconcile(
      entries,
      accounts(),
    ).reconcile(currency: 'YER');

    // 1) التوازن العام
    final totals = result['totals'] as Map<String, dynamic>;
    expect(totals['balanced'], isTrue);
    expect(totals['debitMinor'], totals['creditMinor']);
    // قبض 5000 + صرف 3000 + قيد 2000 = 10000
    expect(totals['debitMinor'], 10000);
    expect(totals['creditMinor'], 10000);

    // 2) أرصدة الحسابات: كل حساب مرحّل يظهر بمدين/دائن صحيحين
    final rows = (result['rows'] as List).cast<Map<String, dynamic>>();
    final byCode = {for (final r in rows) '${r['code']}': r};
    final cashCode = '${cash['code']}';
    // الصندوق: مدين 5000 (قبض) + دائن 3000 (صرف) + دائن 2000 (قيد يدوي) = رصيد 0
    expect(byCode[cashCode]!['debitMinor'], 5000);
    expect(byCode[cashCode]!['creditMinor'], 5000);
    expect(byCode[cashCode]!['balanceMinor'], 0);

    // 3) أي قيد غير مرحّل (بلا immutable) لا يدخل التقرير
    store.put(
      type: StockBook.journalType,
      id: 'mj:a:mj-draft',
      payload: {
        'id': 'mj:a:mj-draft',
        'company_id': 'a',
        'currency': 'YER',
        'booked_at': '2026-12-06T00:00:00.000Z',
        'immutable': false,
        'lines': [
          {'account': cashCode, 'debit': 999999, 'credit': 0, 'memo': ''},
        ],
      },
    );
    final after = JournalLedgerReconcile(store.list(StockBook.journalType), accounts())
        .reconcile(currency: 'YER');
    expect((after['totals'] as Map)['debitMinor'], 10000);
  });

  test('رفض حساب خارج دليل الحسابات ورفض عملة غير صالحة', () {
    final entries = [
      {
        'id': 'x',
        'company_id': 'a',
        'currency': 'YER',
        'immutable': true,
        'lines': [
          {'account': '9999', 'debit': 10, 'credit': 0},
        ],
      },
    ];
    expect(
      () => JournalLedgerReconcile(entries, accounts()).reconcile(currency: 'YER'),
      throwsA(isA<StateError>().having(
        (e) => e.message,
        'msg',
        contains('posting_account_invalid'),
      )),
    );
    expect(
      () => JournalLedgerReconcile(const [], const {}).reconcile(currency: 'yy'),
      throwsStateError,
    );
  });
}

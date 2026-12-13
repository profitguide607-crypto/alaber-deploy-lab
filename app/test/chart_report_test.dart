import 'package:app/features/accounting/chart_report.dart';
import 'package:app/features/accounting/default_chart_of_accounts.dart';
import 'package:app/features/accounting/local_journal.dart';
import 'package:flutter_test/flutter_test.dart';

List<Map<String, dynamic>> accountsOf(String c) =>
    DefaultChart.accounts.map((ChartAccount a) => a.toRow(c)).toList();

void main() {
  const String c = 'cmp-alaber';
  final DateTime at = DateTime(2026, 10, 28);

  group('ميزان المراجعة', () {
    test('صف لكل ورقة بلا دمج في الأب', () {
      final List<JournalEntry> entries = <JournalEntry>[
        saleEntry(
          id: 's1',
          companyId: c,
          currency: 'YER',
          subtotal: 30000,
          shipping: 2000,
          tax: 0,
          paid: 32000,
          cost: 20000,
          at: at,
          cash: DefaultChart.codeFor(ChartRole.wallet1),
        ),
        saleEntry(
          id: 's2',
          companyId: c,
          currency: 'YER',
          subtotal: 15000,
          shipping: 0,
          tax: 0,
          paid: 15000,
          cost: 10000,
          at: at,
          cash: DefaultChart.codeFor(ChartRole.bank1),
        ),
      ];
      final TrialBalance tb = buildTrialBalance(
        entries: entries,
        accounts: accountsOf(c),
        companyId: c,
      );
      expect(tb.balanced, isTrue);
      expect(tb.totalDebit, tb.totalCredit);
      expect(tb.parentPostings, isEmpty);
      final Map<String, TrialBalanceRow> m = <String, TrialBalanceRow>{
        for (final TrialBalanceRow r in tb.rows) r.code: r,
      };
      expect(m['1130']!.debit, 32000);
      expect(m['1110']!.debit, 15000);
      expect(m['4110']!.credit, 45000);
      expect(m['4210']!.credit, 2000);
      expect(m['5110']!.debit, 30000);
      expect(m['1310']!.credit, 30000);
      for (final String p in <String>['1100', '4000', '4200', '5000', '1300']) {
        expect(m.containsKey(p), isFalse, reason: 'حساب رئيسي ظهر: $p');
      }
    });

    test('قيد شركة أخرى لا يظهر', () {
      final List<JournalEntry> entries = <JournalEntry>[
        saleEntry(
          id: 'a',
          companyId: c,
          currency: 'YER',
          subtotal: 15000,
          shipping: 0,
          tax: 0,
          paid: 15000,
          cost: 9000,
          at: at,
        ),
        saleEntry(
          id: 'b',
          companyId: 'cmp-novaclear',
          currency: 'YER',
          subtotal: 70000,
          shipping: 0,
          tax: 0,
          paid: 70000,
          cost: 40000,
          at: at,
        ),
      ];
      final TrialBalance tb = buildTrialBalance(
        entries: entries,
        accounts: accountsOf(c),
        companyId: c,
      );
      expect(tb.totalDebit, 24000);
      expect(tb.active.length, 4);
    });

    test('قائمة الدخل: مبيعات وشحن صفّان وصافي ربح صحيح', () {
      final List<JournalEntry> entries = <JournalEntry>[
        saleEntry(
          id: 'p1',
          companyId: c,
          currency: 'YER',
          subtotal: 60000,
          shipping: 4000,
          tax: 0,
          paid: 64000,
          cost: 40000,
          at: at,
        ),
      ];
      final IncomeStatement income = buildIncomeStatement(
        buildTrialBalance(
          entries: entries,
          accounts: accountsOf(c),
          companyId: c,
        ),
      );
      expect(income.revenue, 64000);
      expect(income.expenses, 40000);
      expect(income.netProfit, 24000);
      expect(income.margin, closeTo(0.375, 0.0001));
      expect(income.revenueRows.length, 2);
    });

    test('مرتجع يخفض الإيراد والتكلفة', () {
      final List<JournalEntry> entries = <JournalEntry>[
        saleEntry(
          id: 'r1',
          companyId: c,
          currency: 'YER',
          subtotal: 30000,
          shipping: 0,
          tax: 0,
          paid: 30000,
          cost: 20000,
          at: at,
        ),
        salesReturnEntry(
          id: 'r2',
          companyId: c,
          currency: 'YER',
          subtotal: 10000,
          shipping: 0,
          tax: 0,
          refunded: 10000,
          cost: 6000,
          at: at,
        ),
      ];
      final TrialBalance tb = buildTrialBalance(
        entries: entries,
        accounts: accountsOf(c),
        companyId: c,
      );
      final IncomeStatement income = buildIncomeStatement(tb);
      expect(tb.balanced, isTrue);
      expect(income.revenue, 20000);
      expect(income.expenses, 14000);
      expect(income.netProfit, 6000);
    });
  });

  group('حارس الترحيل', () {
    test('قيد على حساب رئيسي يُرفض', () {
      final JournalBook book = JournalBook(
        postingCodes: DefaultChart.postingCodes,
      );
      final JournalEntry bad = JournalEntry(
        id: 'bad',
        companyId: c,
        currency: 'YER',
        memo: 'رئيسي',
        lines: <JournalLine>[
          const JournalLine(account: '1100', debit: 100),
          const JournalLine(account: '4110', credit: 100),
        ],
        bookedAt: at,
      );
      expect(bad.isBalanced, isTrue);
      expect(() => book.post(bad), throwsStateError);
      expect(book.entries, isEmpty);
    });

    test('قيد على الأوراق يُقبل', () {
      final JournalBook book = JournalBook(
        postingCodes: DefaultChart.postingCodes,
      );
      expect(
        book.post(
          saleEntry(
            id: 'ok',
            companyId: c,
            currency: 'YER',
            subtotal: 15000,
            shipping: 0,
            tax: 0,
            paid: 15000,
            cost: 10000,
            at: at,
          ),
        ),
        isTrue,
      );
      expect(book.balanced, isTrue);
      expect(DefaultChart.postingCodes.length, 38);
      expect(
        DefaultChart.postingCodes,
        containsAll([
          DefaultChart.codeFor(ChartRole.salesReturns),
          DefaultChart.codeFor(ChartRole.customerCredits),
        ]),
      );
      expect(DefaultChart.postingCodes, isNot(contains('1100')));
    });
  });
}

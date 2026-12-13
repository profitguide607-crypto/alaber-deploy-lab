import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/accounting/local_journal.dart';

void main() {
  final DateTime at = DateTime(2026, 10, 28);

  test('بيع نقدي كامل يتوازن ويسجل الإيراد والتكلفة', () {
    final JournalEntry e = saleEntry(
      id: 's1', companyId: 'cmp-alaber', currency: 'YER',
      subtotal: 30000, shipping: 2000, tax: 0, paid: 32000, cost: 18000, at: at,
    );
    expect(e.isBalanced, isTrue, reason: '${e.totalDebit} != ${e.totalCredit}');
    final JournalBook book = JournalBook()..post(e);
    final Map<String, int> tb = book.trialBalance(companyId: 'cmp-alaber');
    expect(tb['1160'], 32000);
    expect(tb['4110'], -30000);
    expect(tb['4210'], -2000);
    expect(tb['5110'], 18000);
    expect(tb['1310'], -18000);
    expect(book.balanced, isTrue);
  });

  test('بيع آجل يفتح ذمة على العميل', () {
    final JournalEntry e = saleEntry(
      id: 's2', companyId: 'cmp-novaclear', currency: 'YER',
      subtotal: 45000, shipping: 0, tax: 0, paid: 15000, cost: 20000, at: at,
    );
    expect(e.isBalanced, isTrue);
    final JournalBook book = JournalBook()..post(e);
    final Map<String, int> tb = book.trialBalance();
    expect(tb['1160'], 15000);
    expect(tb['1230'], 30000);
    expect(book.balanced, isTrue);
  });

  test('قيد غير متوازن يُرفض ولا يفسد الدفتر', () {
    final JournalEntry bad = JournalEntry(
      id: 'bad', companyId: 'x', currency: 'YER', memo: 'خطأ', bookedAt: at,
      lines: const <JournalLine>[
        JournalLine(account: '1100', debit: 100),
        JournalLine(account: '4000', credit: 90),
      ],
    );
    expect(bad.isBalanced, isFalse);
    expect(() => JournalBook().post(bad), throwsStateError);
  });

  test('الترحيل مرة واحدة فقط لنفس المعرّف', () {
    final JournalBook book = JournalBook();
    final JournalEntry e = saleEntry(
      id: 'dup', companyId: 'c', currency: 'YER',
      subtotal: 1000, shipping: 0, tax: 0, paid: 1000, cost: 0, at: at,
    );
    expect(book.post(e), isTrue);
    expect(book.post(e), isFalse);
    expect(book.entries.length, 1);
    expect(book.totalDebit, book.totalCredit);
  });

  test('سطر لا يحمل مديناً ودائناً معاً', () {
    expect(
      () => JournalLine(account: '1100', debit: 10, credit: 10),
      throwsA(isA<AssertionError>()),
    );
  });
}

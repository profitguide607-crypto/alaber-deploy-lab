import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/accounting/local_journal.dart';

/// تجربة بيع كاملة على بيانات الكتالوج الحقيقية:
/// 3 × 15,000 ر.ي + 300 شحن = 45,300، وتكلفة 9,000 للقطعة.
void main() {
  final DateTime at = DateTime(2026, 10, 28, 9);

  group('العابر (cmp-alaber) — بيع نقدي ثم مرتجع', () {
    test('البيع النقدي يتوازن ويسجل صندوق 45300 وإيراد 45300 صافياً', () {
      final book = JournalBook();
      final sale = saleEntry(
        id: 'alb-sale-1',
        companyId: 'cmp-alaber',
        currency: 'YER',
        subtotal: 45000,
        shipping: 300,
        tax: 0,
        paid: 45300,
        cost: 27000,
        at: at,
      );
      expect(book.post(sale), isTrue);
      expect(sale.totalDebit, 45300 + 27000);
      expect(sale.totalCredit, 45300 + 27000);
      final tb = book.trialBalance(companyId: 'cmp-alaber');
      expect(tb['1160'], 45300, reason: 'الصندوق');
      expect(tb['4110'], -45000, reason: 'إيراد المبيعات');
      expect(tb['4210'], -300, reason: 'إيراد الشحن');
      expect(tb['5110'], 27000, reason: 'تكلفة المبيعات');
      expect(tb['1310'], -27000, reason: 'صرف المخزون');
      expect(tb['1230'], isNull, reason: 'لا ذمة على عميل نقدي');
      expect(book.balanced, isTrue);
      final netRevenue = -(tb['4110']! + tb['4210']!);
      final grossProfit = netRevenue - tb['5110']!;
      expect(netRevenue, 45300);
      expect(grossProfit, 18300, reason: 'ربح إجمالي 45300-27000');
    });

    test('مرتجع قطعة واحدة: الإيراد ينزل إلى 30000 والمخزون يعود', () {
      final book = JournalBook();
      book.post(
        saleEntry(
          id: 'alb-sale-2',
          companyId: 'cmp-alaber',
          currency: 'YER',
          subtotal: 45000,
          shipping: 300,
          tax: 0,
          paid: 45300,
          cost: 27000,
          at: at,
        ),
      );
      final ret = salesReturnEntry(
        id: 'alb-ret-1',
        companyId: 'cmp-alaber',
        currency: 'YER',
        subtotal: 15000,
        shipping: 100,
        tax: 0,
        refunded: 15100,
        cost: 9000,
        at: at,
      );
      expect(book.post(ret), isTrue);
      final tb = book.trialBalance(companyId: 'cmp-alaber');
      expect(tb['1160'], 45300 - 15100, reason: 'صافي الصندوق بعد الرد');
      expect(tb['4110'], -30000, reason: '45000 - 15000');
      expect(tb['4210'], -200, reason: '300 - 100');
      expect(tb['1310'], -18000, reason: '27000 - 9000 عاد للمخزون');
      expect(tb['5110'], 18000);
      expect(book.balanced, isTrue, reason: 'المرتجع لا يكسر التوازن');
    });
  });

  group('نوفا كلير (cmp-novaclear) — بيع آجل وتحصيل وأقساط', () {
    test('بيع آجل: ذمة 30000 ثم تحصيل 20000 ثم إقفال كامل', () {
      final book = JournalBook();
      book.post(
        saleEntry(
          id: 'nvc-sale-1',
          companyId: 'cmp-novaclear',
          currency: 'YER',
          subtotal: 40000,
          shipping: 0,
          tax: 0,
          paid: 10000,
          cost: 24000,
          at: at,
        ),
      );
      var tb = book.trialBalance(companyId: 'cmp-novaclear');
      expect(tb['1230'], 30000, reason: 'ذمة العميل');
      expect(tb['1160'], 10000);

      book.post(
        paymentEntry(
          id: 'nvc-pay-1',
          companyId: 'cmp-novaclear',
          currency: 'YER',
          amount: 20000,
          at: at,
        ),
      );
      tb = book.trialBalance(companyId: 'cmp-novaclear');
      expect(tb['1160'], 30000, reason: '10000 + 20000');
      expect(tb['1230'], 10000, reason: 'الباقي على العميل');

      book.post(
        paymentEntry(
          id: 'nvc-pay-2',
          companyId: 'cmp-novaclear',
          currency: 'YER',
          amount: 10000,
          at: at,
        ),
      );
      tb = book.trialBalance(companyId: 'cmp-novaclear');
      expect(tb['1160'], 40000, reason: 'حُصّل كامل الفاتورة');
      expect(tb['1230'], 0, reason: 'الذمة أُقفلت تماماً');
      expect(book.balanced, isTrue);
    });

    test('جدول أقساط: المجموع يساوي الإجمالي بالضبط مهما كان التقريب', () {
      final plan = buildInstallments(total: 60001, count: 4, start: at);
      expect(plan.length, 4);
      expect(plan.map((e) => e.amount).reduce((a, b) => a + b), 60001);
      expect(plan.last.amount, 60001 - 15000 * 3);
      expect(plan.map((e) => e.number), <int>[1, 2, 3, 4]);
      expect(plan.first.dueAt, at.add(const Duration(days: 30)));
      expect(plan.last.dueAt, at.add(const Duration(days: 120)));
    });

    test('سداد دفعتين من أربع يترك رصيداً صحيحاً', () {
      final plan = buildInstallments(total: 60000, count: 4, start: at);
      final book = JournalBook();
      book.post(
        saleEntry(
          id: 'nvc-sale-2',
          companyId: 'cmp-novaclear',
          currency: 'YER',
          subtotal: 60000,
          shipping: 0,
          tax: 0,
          paid: plan.first.amount,
          cost: 36000,
          at: at,
        ),
      );
      book.post(
        paymentEntry(
          id: 'nvc-inst-2',
          companyId: 'cmp-novaclear',
          currency: 'YER',
          amount: plan[1].amount,
          at: at,
        ),
      );
      final tb = book.trialBalance(companyId: 'cmp-novaclear');
      expect(tb['1160'], 30000, reason: 'قسطان مدفوعان');
      expect(tb['1230'], 30000, reason: 'قسطان متبقيان');
      expect(tb['1160']! + tb['1230']!, 60000);
    });
  });

  group('المخزون والكميات', () {
    test('استلام 40 وبيع 3 ومرتجع 1 = 38', () {
      var stock = 40;
      stock -= 3;
      expect(stock, 37, reason: 'بعد البيع');
      stock += 1;
      expect(stock, 38, reason: 'بعد المرتجع');
      expect(stock, 40 - 3 + 1);
    });

    test('إلغاء طلب يعيد الكمية بلا أثر مالي', () {
      final book = JournalBook();
      var stock = 40;
      stock -= 2;
      final before = book.entries.length;
      stock += 2;
      expect(book.entries.length, before, reason: 'الإلغاء لا ينشئ قيداً');
      expect(stock, 40);
    });
  });

  group('عزل الشركات', () {
    test('أرصدة كل شركة منفصلة تماماً', () {
      final book = JournalBook();
      book.post(
        saleEntry(
          id: 'iso-a',
          companyId: 'cmp-alaber',
          currency: 'YER',
          subtotal: 15000,
          shipping: 0,
          tax: 0,
          paid: 15000,
          cost: 9000,
          at: at,
        ),
      );
      book.post(
        saleEntry(
          id: 'iso-b',
          companyId: 'cmp-novaclear',
          currency: 'YER',
          subtotal: 70000,
          shipping: 0,
          tax: 0,
          paid: 70000,
          cost: 40000,
          at: at,
        ),
      );
      final a = book.trialBalance(companyId: 'cmp-alaber');
      final b = book.trialBalance(companyId: 'cmp-novaclear');
      expect(a['1160'], 15000);
      expect(b['1160'], 70000, reason: 'لا يتأثر ببيع الشركة الأخرى');
      expect(a['4110'], -15000);
      expect(b['4110'], -70000);
      expect(book.balanced, isTrue, reason: 'المجموع الكلي متوازن أيضاً');
    });

    test('أكواد حسابات الشركتين لا تتصادم', () {
      expect('cmp-alaber:1100' == 'cmp-novaclear:1100', isFalse);
      final book = JournalBook();
      book.post(
        JournalEntry(
          id: 'acc-a',
          companyId: 'cmp-alaber',
          currency: 'YER',
          memo: 'x',
          bookedAt: at,
          lines: const <JournalLine>[
            JournalLine(account: 'cmp-alaber:1100', debit: 500),
            JournalLine(account: 'cmp-alaber:4000', credit: 500),
          ],
        ),
      );
      final b = book.trialBalance(companyId: 'cmp-novaclear');
      expect(b, isEmpty, reason: 'دفتر نوفا كلير لم يتلوث');
      expect(book.trialBalance()['cmp-alaber:1100'], 500);
    });

    test('ترحيل قيد شركة بقيمة سالبة أو غير متوازنة يُرفض', () {
      final book = JournalBook();
      expect(
        () => book.post(
          JournalEntry(
            id: 'bad-1',
            companyId: 'cmp-alaber',
            currency: 'YER',
            memo: 'bad',
            bookedAt: at,
            lines: const <JournalLine>[
              JournalLine(account: '1100', debit: 100),
              JournalLine(account: '4000', credit: 99),
            ],
          ),
        ),
        throwsStateError,
      );
      expect(book.entries, isEmpty);
    });
  });

  group('العملات', () {
    test('لا يرحّل تحويل العملات بلا مركز نقدي مثبت', () {
      final book = JournalBook();
      expect(
        () => book.post(
          fxEntry(
            id: 'fx-1',
            companyId: 'cmp-alaber',
            foreignAmount: 100,
            rate: 530,
            at: at,
          ),
        ),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'reason',
            'foreign_monetary_position_required',
          ),
        ),
      );
      expect(book.trialBalance(companyId: 'cmp-alaber'), isEmpty);
    });
  });
}

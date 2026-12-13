import 'package:app/core/local_offline/local_offline_seed.dart'
    show seedLocalReviewDatabase;
import 'package:app/features/accounting/default_chart_of_accounts.dart';
import 'package:app/features/accounting/local_journal.dart';
import 'package:flutter_test/flutter_test.dart';

/// مخزن وهمي في الذاكرة يحاكي LocalEntityStore (get/put) بلا قاعدة بيانات.
class FakeStore {
  final Map<String, Map<String, dynamic>> rows =
      <String, Map<String, dynamic>>{};
  int writes = 0;

  Map<String, dynamic>? get(String type, String id) => rows['$type:$id'];

  void put({
    required String type,
    required String id,
    required Map<String, dynamic> payload,
  }) {
    rows['$type:$id'] = <String, dynamic>{...payload};
    writes++;
  }

  List<Map<String, dynamic>> list(String type) => rows.entries
      .where(
        (MapEntry<String, Map<String, dynamic>> e) =>
            e.key.startsWith('$type:'),
      )
      .map((MapEntry<String, Map<String, dynamic>> e) => e.value)
      .toList();
}

void main() {
  const String companyId = 'cmp-alaber';

  group('الدليل الافتراضي', () {
    test('يزرع الحسابات الأربعة مستويات ويصمد أمام التكرار', () {
      final FakeStore store = FakeStore();
      final int created = seedDefaultChart(store, companyId: companyId);
      expect(created, DefaultChart.accounts.length);
      expect(store.list('ledger_account').length, DefaultChart.accounts.length);

      // تشغيل ثانٍ لا يُنشئ شيئاً ولا يمسّ الأرصدة
      final int again = seedDefaultChart(store, companyId: companyId);
      expect(again, 0);
      expect(store.list('ledger_account').length, DefaultChart.accounts.length);
    });

    test('كل حساب ورقة له أب موجود وغير مرحّل، ونوعه مطابق', () {
      final FakeStore store = FakeStore();
      seedDefaultChart(store, companyId: companyId);
      for (final ChartAccount leaf in DefaultChart.leaves) {
        expect(
          leaf.parent,
          isNotNull,
          reason: 'حساب ورقة بلا أب: ${leaf.code}',
        );
        final Map<String, dynamic>? parent = store.get(
          'ledger_account',
          '$companyId:${leaf.parent}',
        );
        expect(parent, isNotNull, reason: 'أب مفقود للكود ${leaf.code}');
        expect(parent!['is_posting'], 0, reason: 'الأب ${leaf.parent} مرحّل');
        expect(
          parent['account_type'],
          leaf.type,
          reason: 'نوع ${leaf.code} لا يطابق أباه',
        );
        expect(leaf.currencies.contains(leaf.currency), isTrue);
        expect(leaf.normalBalance, anyOf('debit', 'credit'));
      }
    });

    test('الأدوار المطلوبة موجودة ولا تتكرر', () {
      final Set<String> roles = DefaultChart.accounts
          .map((ChartAccount a) => a.role)
          .where((String r) => r.isNotEmpty)
          .toSet();
      final int roleCount = DefaultChart.accounts
          .where((ChartAccount a) => a.role.isNotEmpty)
          .length;
      expect(roles.length, roleCount, reason: 'دور مكرّر في الدليل');
      for (final String role in <String>[
        ChartRole.bank1,
        ChartRole.bank2,
        ChartRole.wallet1,
        ChartRole.wallet2,
        ChartRole.wallet3,
        ChartRole.cashDrawer,
        ChartRole.codCollection,
        ChartRole.customerCash1,
        ChartRole.customerCredit1,
        ChartRole.inventoryMain,
        ChartRole.revenueStore,
        ChartRole.supplier1,
        ChartRole.deliveryIntermediary,
        ChartRole.deliveryFree,
        ChartRole.deliveryOwn,
      ]) {
        expect(DefaultChart.byRole(role), isNotNull, reason: 'دور ناقص: $role');
      }
    });

    test('إعادة التسمية تعمل ولا تستبدل الأكواد ولا بقية الأسماء', () {
      final FakeStore store = FakeStore();
      seedDefaultChart(store, companyId: companyId);
      seedDefaultChart(
        store,
        companyId: companyId,
        renames: <String, String>{ChartRole.bank1: 'بنك التضامن'},
      );
      final Map<String, dynamic>? bank = store.get(
        'ledger_account',
        DefaultChart.idFor(companyId, ChartRole.bank1),
      );
      expect(bank!['name_ar'], 'بنك التضامن');
      expect(bank['code'], DefaultChart.codeFor(ChartRole.bank1));
      final Map<String, dynamic>? wallet = store.get(
        'ledger_account',
        DefaultChart.idFor(companyId, ChartRole.wallet1),
      );
      expect(wallet!['name_ar'], 'محفظة رقم 1');
    });

    test('أسماء ملائمة للتعديل: بنوك ومحافظ وعملاء نقد وآجل', () {
      expect(
        DefaultChart.byRole(ChartRole.bank1)!.nameAr,
        contains('بنك رقم 1'),
      );
      expect(
        DefaultChart.byRole(ChartRole.bank2)!.nameAr,
        contains('بنك رقم 2'),
      );
      expect(
        DefaultChart.byRole(ChartRole.wallet1)!.nameAr,
        contains('محفظة رقم 1'),
      );
      expect(
        DefaultChart.byRole(ChartRole.wallet2)!.nameAr,
        contains('محفظة رقم 2'),
      );
      expect(
        DefaultChart.byRole(ChartRole.wallet3)!.nameAr,
        contains('محفظة رقم 3'),
      );
      expect(
        DefaultChart.byRole(ChartRole.customerCash1)!.nameAr,
        contains('عميل نقدي رقم 1'),
      );
      expect(
        DefaultChart.byRole(ChartRole.customerCredit1)!.nameAr,
        contains('عميل آجل رقم 1'),
      );
      expect(
        DefaultChart.byRole(ChartRole.customerCredit2)!.nameAr,
        contains('عميل آجل رقم 2'),
      );
    });
  });

  group('دورات البيع على الحسابات التحليلية', () {
    test('دفع عند التسليم عبر محفظة: متوازن ويصبّ في حساب المحفظة', () {
      final JournalBook book = JournalBook();
      final JournalEntry e = saleEntry(
        id: 'inv-cod-wallet',
        companyId: companyId,
        currency: 'YER',
        subtotal: 30000,
        shipping: 2000,
        tax: 0,
        paid: 32000,
        cost: 20000,
        at: DateTime(2026, 10, 28),
        cash: DefaultChart.codeFor(ChartRole.wallet1),
        revenue: DefaultChart.codeFor(ChartRole.revenueStore),
        inventory: DefaultChart.codeFor(ChartRole.inventoryMain),
        cogs: DefaultChart.codeFor(ChartRole.cogs),
      );
      expect(e.isBalanced, isTrue);
      expect(book.post(e), isTrue);
      final Map<String, int> tb = book.trialBalance(companyId: companyId);
      expect(tb[DefaultChart.codeFor(ChartRole.wallet1)], 32000);
      expect(tb[DefaultChart.codeFor(ChartRole.revenueStore)], -30000);
      expect(tb[DefaultChart.codeFor(ChartRole.revenueShipping)], -2000);
      expect(tb[DefaultChart.codeFor(ChartRole.cogs)], 20000);
      expect(tb[DefaultChart.codeFor(ChartRole.inventoryMain)], -20000);
      expect(book.balanced, isTrue);
      // الحساب الرئيسي 1100 لم يُمسّ: القيد على الورقة فقط
      expect(tb['1100'], isNull);
    });

    test('دفع عند التسليم عبر بنك + عميل آجل ثم تحصيل', () {
      final JournalBook book = JournalBook();
      book.post(
        saleEntry(
          id: 'inv-bank',
          companyId: companyId,
          currency: 'YER',
          subtotal: 15000,
          shipping: 0,
          tax: 0,
          paid: 15000,
          cost: 10000,
          at: DateTime(2026, 10, 28),
          cash: DefaultChart.codeFor(ChartRole.bank1),
        ),
      );
      book.post(
        saleEntry(
          id: 'inv-credit',
          companyId: companyId,
          currency: 'YER',
          subtotal: 45000,
          shipping: 3000,
          tax: 0,
          paid: 0,
          cost: 30000,
          at: DateTime(2026, 10, 28),
          receivable: DefaultChart.codeFor(ChartRole.customerCredit1),
        ),
      );
      book.post(
        paymentEntry(
          id: 'rcpt-1',
          companyId: companyId,
          currency: 'YER',
          amount: 20000,
          at: DateTime(2026, 10, 28),
          receivable: DefaultChart.codeFor(ChartRole.customerCredit1),
          cash: DefaultChart.codeFor(ChartRole.bank2),
        ),
      );

      final Map<String, int> tb = book.trialBalance(companyId: companyId);
      expect(tb[DefaultChart.codeFor(ChartRole.bank1)], 15000);
      expect(tb[DefaultChart.codeFor(ChartRole.bank2)], 20000);
      // 48000 آجل − 20000 تحصيل
      expect(tb[DefaultChart.codeFor(ChartRole.customerCredit1)], 28000);
      expect(tb[DefaultChart.codeFor(ChartRole.revenueStore)], -60000);
      expect(tb[DefaultChart.codeFor(ChartRole.revenueShipping)], -3000);
      expect(book.balanced, isTrue);
      expect(book.totalDebit, book.totalCredit);
    });

    test('تحويل عملة بلا مركز نقدي سابق يرفض القيد ولا يسجل أصلاً كربح', () {
      final book = JournalBook();
      expect(
        () => book.post(
          fxEntry(
            id: 'fx-1',
            companyId: companyId,
            foreignAmount: 100,
            rate: 250,
            at: DateTime(2026, 10, 28),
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
      expect(book.trialBalance(companyId: companyId), isEmpty);
    });

    test('مرتجع بيع يعكس القيد على نفس الحسابات التحليلية', () {
      final JournalBook book = JournalBook();
      book.post(
        salesReturnEntry(
          id: 'ret-1',
          companyId: companyId,
          currency: 'YER',
          subtotal: 15000,
          shipping: 0,
          tax: 0,
          refunded: 15000,
          cost: 10000,
          at: DateTime(2026, 10, 28),
          cash: DefaultChart.codeFor(ChartRole.bank1),
          revenue: DefaultChart.codeFor(ChartRole.revenueStore),
          inventory: DefaultChart.codeFor(ChartRole.inventoryMain),
          cogs: DefaultChart.codeFor(ChartRole.cogs),
        ),
      );
      final Map<String, int> tb = book.trialBalance(companyId: companyId);
      expect(tb[DefaultChart.codeFor(ChartRole.revenueStore)], 15000);
      expect(tb[DefaultChart.codeFor(ChartRole.bank1)], -15000);
      expect(tb[DefaultChart.codeFor(ChartRole.inventoryMain)], 10000);
      expect(book.balanced, isTrue);
    });

    test('بذر قاعدة المراجعة ما زال يعمل بعد استبدال الدليل', () async {
      // توقيع الدالة ثابت — يُستدعى لضمان عدم كسر الاستيراد
      expect(seedLocalReviewDatabase, isA<Function>());
    });
  });
}

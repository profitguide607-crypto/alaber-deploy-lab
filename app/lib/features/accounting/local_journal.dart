/// قيد مزدوج محلي: كل قيد يجب أن يتوازن (مدين = دائن) بنفس العملة.
/// القيم بوحدات العملة الطبيعية (YER بلا كسور) — لا minor units ولا ×100.
library;

import 'default_chart_of_accounts.dart';

class JournalLine {
  const JournalLine({
    required this.account,
    this.debit = 0,
    this.credit = 0,
    this.memo = '',
  }) : assert(debit >= 0 && credit >= 0),
       assert(debit == 0 || credit == 0, 'السطر لا يحمل مديناً ودائناً معاً');

  final String account;
  final int debit;
  final int credit;
  final String memo;

  int get signed => debit - credit;

  @override
  String toString() => '$account ${debit > 0 ? 'DR $debit' : 'CR $credit'}';
}

class JournalEntry {
  JournalEntry({
    required this.id,
    required this.companyId,
    required this.currency,
    required this.memo,
    required this.lines,
    required this.bookedAt,
    this.entryNumber,
  });

  final String id;
  final String companyId;
  final String currency;
  final String memo;
  final List<JournalLine> lines;
  final DateTime bookedAt;

  /// رقم تسلسلي قصير (أرقام فقط) للعرض والمتابعة المحاسبية —
  /// معرّف التخزين (id) لا يتغير إطلاقاً.
  final String? entryNumber;

  int get totalDebit => lines.fold(0, (s, l) => s + l.debit);
  int get totalCredit => lines.fold(0, (s, l) => s + l.credit);
  bool get isBalanced => totalDebit == totalCredit && lines.isNotEmpty;
}

class JournalBook {
  /// عند تمرير [postingCodes] يصبح الترحيل على أي حساب غير تحليلي خطأً صريحاً.
  JournalBook({this.postingCodes});

  final Set<String>? postingCodes;
  final List<JournalEntry> _entries = <JournalEntry>[];
  final Set<String> _seen = <String>{};

  List<JournalEntry> get entries => List.unmodifiable(_entries);

  /// idempotent: نفس المعرّف لا يُرحَّل مرتين (أثر إعادة المحاولة في المزامنة).
  bool post(JournalEntry entry) {
    if (!entry.isBalanced) {
      throw StateError(
        'قيد غير متوازن: ${entry.id} (${entry.totalDebit} ≠ ${entry.totalCredit})',
      );
    }
    final Set<String>? allowed = postingCodes;
    if (allowed != null) {
      for (final JournalLine line in entry.lines) {
        if (!allowed.contains(line.account)) {
          throw StateError(
            'ترحيل مرفوض على حساب رئيسي: ${line.account} في ${entry.id}',
          );
        }
      }
    }
    if (!_seen.add(entry.id)) return false;
    _entries.add(entry);
    return true;
  }

  /// أرصدة الحسابات بعملة القيد: موجب = مدين، سالب = دائن.
  Map<String, int> trialBalance({String? companyId, String? currency}) {
    final codes = _entries
        .where((e) => companyId == null || e.companyId == companyId)
        .map((e) => e.currency)
        .toSet();
    if (currency == null && codes.length > 1) {
      throw StateError('currency_selection_required');
    }
    final out = <String, int>{};
    for (final e in _entries) {
      if (companyId != null && e.companyId != companyId) continue;
      if (currency != null && e.currency != currency) continue;
      for (final l in e.lines) {
        out[l.account] = (out[l.account] ?? 0) + l.signed;
      }
    }
    return out;
  }

  void _singleCurrency() {
    if (_entries.map((e) => e.currency).toSet().length > 1) {
      throw StateError('currency_selection_required');
    }
  }

  int get totalDebit {
    _singleCurrency();
    return _entries.fold(0, (s, e) => s + e.totalDebit);
  }

  int get totalCredit {
    _singleCurrency();
    return _entries.fold(0, (s, e) => s + e.totalCredit);
  }

  bool get balanced => _entries.every((entry) => entry.isBalanced);
}

/// ترحيل بيع: قيد الإيراد + قيد التكلفة. الشحن إيراد مستقل (4200).
JournalEntry saleEntry({
  required String id,
  required String companyId,
  required String currency,
  required int subtotal,
  required int shipping,
  required int tax,
  required int paid,
  required int cost,
  required DateTime at,
  String revenue = DefaultChart.codeRevenueStore,
  String shippingRevenue = DefaultChart.codeRevenueShipping,
  String taxAccount = DefaultChart.codeTaxSales,
  String receivable = DefaultChart.codeReceivableGeneral,
  String cash = DefaultChart.codeCashDrawer,
  String cogs = DefaultChart.codeCogs,
  String inventory = DefaultChart.codeInventoryMain,
}) {
  final due = subtotal + shipping + tax - paid;
  if (due < 0) throw ArgumentError('المدفوع أكبر من الإجمالي');
  final lines = <JournalLine>[
    if (paid > 0) JournalLine(account: cash, debit: paid, memo: 'مقبوض'),
    if (due > 0) JournalLine(account: receivable, debit: due, memo: 'آجل'),
    JournalLine(account: revenue, credit: subtotal, memo: 'مبيعات'),
    if (shipping > 0)
      JournalLine(account: shippingRevenue, credit: shipping, memo: 'شحن'),
    if (tax > 0) JournalLine(account: taxAccount, credit: tax, memo: 'ضريبة'),
    if (cost > 0) JournalLine(account: cogs, debit: cost, memo: 'تكلفة'),
    if (cost > 0)
      JournalLine(account: inventory, credit: cost, memo: 'صرف مخزون'),
  ];
  return JournalEntry(
    id: id,
    companyId: companyId,
    currency: currency,
    memo: 'فاتورة بيع',
    lines: lines,
    bookedAt: at,
  );
}

/// Legacy signature retained for compatibility, but not a valid FX posting.
/// A realized difference requires original foreign quantity, carrying value,
/// functional currency and settlement evidence. Never credit the entire
/// converted principal to FX income or assume a hard-coded base currency.
JournalEntry fxEntry({
  required String id,
  required String companyId,
  required int foreignAmount,
  required double rate,
  required DateTime at,
  String fxAccount = DefaultChart.codeFxRealized,
  String baseAsset = DefaultChart.codeCashDrawer,
}) {
  throw StateError('foreign_monetary_position_required');
}

/// تحصيل دفعة من عميل آجل: يخفض الذمة ويزيد الصندوق بنفس المبلغ.
JournalEntry paymentEntry({
  required String id,
  required String companyId,
  required String currency,
  required int amount,
  required DateTime at,
  String cash = DefaultChart.codeCashDrawer,
  String receivable = DefaultChart.codeReceivableGeneral,
  String memo = 'تحصيل من عميل',
}) {
  if (amount <= 0) throw ArgumentError('مبلغ التحصيل يجب أن يكون أكبر من صفر');
  return JournalEntry(
    id: id,
    companyId: companyId,
    currency: currency,
    memo: memo,
    lines: <JournalLine>[
      JournalLine(account: cash, debit: amount, memo: 'نقد'),
      JournalLine(account: receivable, credit: amount, memo: 'إقفال ذمة'),
    ],
    bookedAt: at,
  );
}

/// مرتجع بيع: عكس القيد الأصلي — تخفيض الإيراد والشحن، إعادة المخزون،
/// وإخراج النقد للمرتجع أو تخفيض الذمة إن لم يُدفع.
JournalEntry salesReturnEntry({
  required String id,
  required String companyId,
  required String currency,
  required int subtotal,
  required int shipping,
  required int tax,
  required int refunded,
  required int cost,
  required DateTime at,
  String revenue = DefaultChart.codeRevenueStore,
  String shippingRevenue = DefaultChart.codeRevenueShipping,
  String taxAccount = DefaultChart.codeTaxSales,
  String cash = DefaultChart.codeCashDrawer,
  String receivable = DefaultChart.codeReceivableGeneral,
  String inventory = DefaultChart.codeInventoryMain,
  String cogs = DefaultChart.codeCogs,
}) {
  final due = subtotal + shipping + tax - refunded;
  if (due < 0) throw ArgumentError('المرتجع المدفوع أكبر من قيمة الفاتورة');
  return JournalEntry(
    id: id,
    companyId: companyId,
    currency: currency,
    memo: 'مرتجع بيع',
    lines: <JournalLine>[
      JournalLine(account: revenue, debit: subtotal, memo: 'عكس مبيعات'),
      if (shipping > 0)
        JournalLine(account: shippingRevenue, debit: shipping, memo: 'عكس شحن'),
      if (tax > 0)
        JournalLine(account: taxAccount, debit: tax, memo: 'عكس ضريبة'),
      if (refunded > 0)
        JournalLine(account: cash, credit: refunded, memo: 'رد نقدي'),
      if (due > 0)
        JournalLine(account: receivable, credit: due, memo: 'إلغاء ذمة'),
      if (cost > 0)
        JournalLine(account: inventory, debit: cost, memo: 'إعادة مخزون'),
      if (cost > 0) JournalLine(account: cogs, credit: cost, memo: 'عكس تكلفة'),
    ],
    bookedAt: at,
  );
}

class Installment {
  const Installment({
    required this.number,
    required this.amount,
    required this.dueAt,
  });
  final int number;
  final int amount;
  final DateTime dueAt;
  @override
  String toString() =>
      '#$number $amount @ ${dueAt.toIso8601String().substring(0, 10)}';
}

/// جدول أقساط: التوزيع متساوٍ والباقي (فروق التقريب) يُضاف للقسط الأخير
/// حتى يكون مجموع الأقساط مساوياً للإجمالي تماماً — لا يضيع ولا يُختلق قرش.
List<Installment> buildInstallments({
  required int total,
  required int count,
  required DateTime start,
  int periodDays = 30,
}) {
  if (total <= 0) throw ArgumentError('إجمالي الأقساط يجب أن يكون أكبر من صفر');
  if (count <= 0) throw ArgumentError('عدد الأقساط يجب أن يكون أكبر من صفر');
  final base = total ~/ count;
  final result = <Installment>[];
  var assigned = 0;
  for (var i = 0; i < count; i++) {
    final last = i == count - 1;
    final amount = last ? total - assigned : base;
    assigned += amount;
    result.add(
      Installment(
        number: i + 1,
        amount: amount,
        dueAt: start.add(Duration(days: periodDays * (i + 1))),
      ),
    );
  }
  return result;
}

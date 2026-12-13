/// تقارير مالية مبنية على القيود: ميزان مراجعة لكل حساب ورقة + قائمة دخل.
///
/// قاعدة العرض: لا تُدمج أوراق الحساب في أبيه. كل صف = حساب تحليلي واحد،
/// والحسابات الرئيسية لا تظهر كصفوف أرصدة.
/// كل المبالغ أعداد صحيحة بعملة القيد (YER) بلا كسور ولا minor units.
library;

import 'local_journal.dart';

class TrialBalanceRow {
  const TrialBalanceRow({
    required this.code,
    required this.name,
    required this.type,
    required this.debit,
    required this.credit,
    required this.isPosting,
  });

  final String code;
  final String name;
  final String type;
  final int debit;
  final int credit;
  final bool isPosting;

  /// موجب = مدين، سالب = دائن.
  int get balance => debit - credit;
  bool get hasActivity => debit != 0 || credit != 0;
}

class TrialBalance {
  const TrialBalance({
    required this.companyId,
    required this.currency,
    required this.rows,
    required this.parentPostings,
  });

  final String companyId;
  final String currency;
  final List<TrialBalanceRow> rows;

  /// أكواد لها حركة وهي غير تحليلية — يجب أن تكون فارغة في نظام سليم.
  final List<String> parentPostings;

  int get totalDebit => rows.fold(0, (int s, TrialBalanceRow r) => s + r.debit);
  int get totalCredit =>
      rows.fold(0, (int s, TrialBalanceRow r) => s + r.credit);
  bool get balanced => totalDebit == totalCredit;
  List<TrialBalanceRow> get active =>
      rows.where((TrialBalanceRow r) => r.hasActivity).toList(growable: false);
}

class IncomeStatement {
  const IncomeStatement({
    required this.currency,
    required this.revenueRows,
    required this.expenseRows,
  });

  final String currency;
  final List<TrialBalanceRow> revenueRows;
  final List<TrialBalanceRow> expenseRows;

  /// موجب دائماً: الإيراد بطبيعته دائن، فتُقلب إشارته للعرض.
  int get revenue => revenueRows.fold(
    0,
    (int s, TrialBalanceRow r) => s + (r.credit - r.debit),
  );
  int get expenses => expenseRows.fold(
    0,
    (int s, TrialBalanceRow r) => s + (r.debit - r.credit),
  );
  int get netProfit => revenue - expenses;
  bool get isProfit => netProfit >= 0;
  double get margin => revenue == 0 ? 0 : netProfit / revenue;
}

/// يبني ميزان المراجعة لشركة واحدة من قيودها فقط.
TrialBalance buildTrialBalance({
  required List<JournalEntry> entries,
  required List<Map<String, dynamic>> accounts,
  required String companyId,
  String currency = 'YER',
}) {
  final Map<String, String> names = <String, String>{};
  final Map<String, String> types = <String, String>{};
  final Set<String> posting = <String>{};
  for (final Map<String, dynamic> a in accounts) {
    if (a.containsKey('_company') && '${a['_company']}' != companyId) continue;
    final String code = '${a['code']}';
    names[code] = '${a['name_ar'] ?? code}';
    types[code] = '${a['account_type'] ?? ''}';
    final Object? flag = a['is_posting'];
    if (flag == 1 || flag == true) posting.add(code);
  }

  final Map<String, int> debit = <String, int>{};
  final Map<String, int> credit = <String, int>{};
  for (final JournalEntry e in entries) {
    if (e.companyId != companyId || e.currency != currency) continue;
    for (final JournalLine l in e.lines) {
      debit[l.account] = (debit[l.account] ?? 0) + l.debit;
      credit[l.account] = (credit[l.account] ?? 0) + l.credit;
    }
  }

  final Set<String> codes = <String>{...debit.keys, ...credit.keys};
  final List<String> sorted = codes.toList()..sort();

  final List<TrialBalanceRow> rows = <TrialBalanceRow>[];
  final List<String> parentOnly = <String>[];
  for (final String code in sorted) {
    final bool isPosting = posting.contains(code);
    if (!isPosting) parentOnly.add(code);
    rows.add(
      TrialBalanceRow(
        code: code,
        name: names[code] ?? code,
        type: types[code] ?? '',
        debit: debit[code] ?? 0,
        credit: credit[code] ?? 0,
        isPosting: isPosting,
      ),
    );
  }

  return TrialBalance(
    companyId: companyId,
    currency: currency,
    rows: rows,
    parentPostings: parentOnly,
  );
}

/// قائمة الدخل من نفس الميزان: إيرادات (revenue) وتكاليف (expense) بالأوراق.
IncomeStatement buildIncomeStatement(TrialBalance balance) {
  final List<TrialBalanceRow> revenue = balance.rows
      .where((TrialBalanceRow r) => r.type == 'revenue' && r.hasActivity)
      .toList(growable: false);
  final List<TrialBalanceRow> expenses = balance.rows
      .where((TrialBalanceRow r) => r.type == 'expense' && r.hasActivity)
      .toList(growable: false);
  return IncomeStatement(
    currency: balance.currency,
    revenueRows: revenue,
    expenseRows: expenses,
  );
}

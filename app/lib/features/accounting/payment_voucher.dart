import 'payment_register.dart';
import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/formatting/financial_numbers.dart';
import 'default_chart_of_accounts.dart';
import 'local_journal.dart';
import 'local_sales_accounting.dart';

/// سند صرف إداري: صرف مستقل من بنك أو محفظة أو صندوق، بعملته وتاريخه،
/// مع قيد مزدوج متوازن معكوس الاتجاه عن سند القبض (مدين: الطرف المستفيد
/// من دليل الحسابات، دائن: مصدر النقد). لا يحوّل عملة أي فاتورة ولا
/// يغيّر مبالغ أي مستند.
class PaymentVoucherService {
  PaymentVoucherService(this.store);
  final LocalEntityStore store;
  static const String docType = 'payment_voucher';

  /// أدوار مصادر النقد المسموحة (نفس أدوار قبض الصندوق).
  static const List<String> sourceRoles = <String>[
    ChartRole.cashDrawer,
    ChartRole.bank1,
    ChartRole.bank2,
    ChartRole.wallet1,
    ChartRole.wallet2,
    ChartRole.wallet3,
    ChartRole.codCollection,
  ];

  Map<String, dynamic> post({
    required String company,
    required String operationId,
    required int amountMinor,
    required String currency,
    required DateTime at,
    required String actor,
    String sourceRole = ChartRole.cashDrawer,
    String payeeName = '',
    String reference = '',
    String? counterpartyAccountCode,
  }) => postLines(
    company: company,
    operationId: operationId,
    currency: currency,
    at: at,
    actor: actor,
    sourceRole: sourceRole,
    payeeName: payeeName,
    reference: reference,
    lines: [('debit', counterpartyAccountCode ?? '', amountMinor)],
  );

  /// سطر = (side, accountCode, amountMinor). يدعم تعدد المدين والدائن:
  /// كل الحسابات تنزل من دليل الحسابات، والموازنة الإجمالية إلزامية
  /// (مجموع المدين = مجموع الدائن) في عملة واحدة للسند.
  Map<String, dynamic> postLines({
    required String company,
    required String operationId,
    required String currency,
    required DateTime at,
    required String actor,
    String sourceRole = ChartRole.cashDrawer,
    String payeeName = '',
    String reference = '',
    required List<(String side, String accountCode, int amountMinor)> lines,
  }) {
    if (operationId.trim().isEmpty) throw StateError('operation_required');
    if (currency.trim().isEmpty) throw StateError('currency_required');
    final id = '$company:$operationId';
    final shortReference = _alaberShortReference(reference);
    final existing = store.get(docType, id);
    if (existing != null) {
      if (existing['amount_minor'] != lines.fold<int>(0, (s, l) => s + l.$3)) {
        throw StateError('idempotency_conflict');
      }
      return existing;
    }
    final unit = store.get('currency', currency);
    if (unit == null) throw StateError('currency_required');
    final digits = (unit['minor_unit'] as num?)?.toInt();
    if (digits == null || digits < 0 || digits > 4) {
      throw StateError('voucher_amount_invalid');
    }
    if (!sourceRoles.contains(sourceRole)) {
      throw StateError('payment_source_invalid');
    }
    // دائن إلزامي: مصدر النقد من دليل الحسابات (أصل نقدي).
    final creditSource = _assetCode(company, sourceRole, currency);
    if (creditSource == null) throw StateError('payment_ledger_required');

    // بناء السطور: أطراف المستخدم مدين/دائن، ومصدر النقد دائن بالفرق.
    final journalLines = <JournalLine>[];
    var totalDebit = 0, totalCredit = 0;
    for (final (side, code, amount) in lines) {
      if (amount <= 0) throw StateError('voucher_amount_invalid');
      if (!_validCode(company, code, currency)) {
        throw StateError('payment_account_invalid: $code');
      }
      if (side == 'debit') {
        totalDebit += amount;
        journalLines.add(JournalLine(account: code, debit: amount));
      } else if (side == 'credit') {
        totalCredit += amount;
        journalLines.add(JournalLine(account: code, credit: amount));
      } else {
        throw StateError('payment_side_invalid');
      }
    }
    // الموازنة الإجمالية: مجموع المدين يجب أن يفوق الدائن بفرق يغطيه
    // مصدر النقد (يُضاف دائناً تلقائياً) — وإلا السند غير متوازن.
    final sourceCredit = totalDebit - totalCredit;
    if (sourceCredit <= 0) {
      throw StateError('payment_lines_unbalanced');
    }
    journalLines.add(JournalLine(account: creditSource, credit: sourceCredit));
    totalCredit += sourceCredit;
    if (totalDebit != totalCredit) {
      throw StateError('payment_lines_unbalanced');
    }
    final memo = PaymentVoucherService.memo(
      sourceRole: sourceRole,
      payee: payeeName,
      reference: shortReference,
      currency: currency,
      amountMinor: totalDebit,
      digits: digits,
      sourceName: accountLabel(store, company, sourceRole),
    );
    final entry = JournalEntry(
      id: 'pv:$company:$operationId',
      companyId: company,
      currency: currency,
      memo: memo,
      bookedAt: at.toUtc(),
      lines: journalLines,
    );
    if (!entry.isBalanced) throw StateError('unbalanced_journal');
    final row = <String, dynamic>{
      'id': operationId,
      'company_id': company,
      '_company': company,
      'voucher_number': 'PV-$operationId',
      'amount_minor': totalDebit,
      'currency': currency,
      'at': at.toUtc().toIso8601String(),
      'minor_unit': digits,
      'source_role': sourceRole,
      'source_account': creditSource,
      'source_label': accountLabel(store, company, sourceRole),
      'payee_name': payeeName.trim(),
      'reference': shortReference,
      'actor_id': actor,
      'memo': memo,
      'lines_count': journalLines.length,
      // التوافق: في المسار أحادي المدين نحفظ حساب الطرف صراحةً
      // (يستخدمه العرض والاختبارات والتقارير)؛ في تعدد الأطراف null.
      'counterparty_account': lines.length == 1 && lines.first.$1 == 'debit'
          ? lines.first.$2
          : null,
    };
    late Map<String, dynamic> registered;
    store.database.transaction(() {
      LocalSalesAccounting(store).post(entry);
      registered = PaymentRegister(store).record(
        company: company,
        operationId: operationId,
        journalId: entry.id,
        data: row,
        at: at,
      );
      store.put(
        type: 'audit_event',
        id: 'payment:$company:$operationId',
        payload: <String, dynamic>{
          'actor_id': actor,
          'company_id': company,
          'action': 'payment_voucher',
          'amount_minor': totalDebit,
          'currency': currency,
          'at': at.toUtc().toIso8601String(),
        },
      );
    });
    return registered;
  }

  /// حسابات الأطراف المستفيدة: مصروفات والتزامات قابلة للترحيل بنفس العملة.
  List<Map<String, dynamic>> payeeAccounts(String company, String currency) =>
      store
          .list('ledger_account')
          .where(
            (r) =>
                (r['_company'] ?? r['company_id']) == company &&
                (r['is_posting'] == 1 || r['is_posting'] == true) &&
                (r['is_active'] == 1 || r['is_active'] == true) &&
                ('${r['currencies'] ?? r['currency']}'
                    .split(RegExp(r'[^A-Z]+'))
                    .contains(currency)) &&
                (r['account_type'] == 'expense' ||
                    '${r['role']}'.startsWith('supplier_') ||
                    '${r['role']}'.startsWith('opex_')),
          )
          .toList();

  List<Map<String, dynamic>> list(String company) {
    final rows = store
        .list(docType)
        .where((r) => (r['_company'] ?? r['company_id']) == company)
        .toList();
    rows.sort((a, b) => '${b['at'] ?? ''}'.compareTo('${a['at'] ?? ''}'));
    return rows;
  }

  int total(String company, String currency) => list(company)
      .where((r) => r['currency'] == currency)
      .fold<int>(
        0,
        (sum, r) => sum + ((r['amount_minor'] as num?)?.toInt() ?? 0),
      );

  String? _assetCode(String company, String role, String currency) {
    final rows = store
        .list('ledger_account')
        .where(
          (row) =>
              (row['_company'] ?? row['company_id']) == company &&
              row['role'] == role &&
              (row['is_posting'] == 1 || row['is_posting'] == true) &&
              (row['is_active'] == 1 || row['is_active'] == true) &&
              row['account_type'] == 'asset' &&
              '${row['currencies'] ?? row['currency'] ?? ''}'
                  .split(RegExp(r'[^A-Z]+'))
                  .contains(currency),
        )
        .toList();
    return rows.length == 1 ? '${rows.single['code']}' : null;
  }

  bool _validCode(String company, String code, String currency) {
    final rows = store
        .list('ledger_account')
        .where(
          (r) =>
              (r['_company'] ?? r['company_id']) == company &&
              '${r['code']}' == code &&
              (r['is_posting'] == 1 || r['is_posting'] == true) &&
              (r['is_active'] == 1 || r['is_active'] == true) &&
              ('${r['currencies'] ?? r['currency'] ?? ''}'
                  .split(RegExp(r'[^A-Z]+'))
                  .contains(currency)),
        )
        .toList();
    return rows.isNotEmpty;
  }

  static String accountLabel(
    LocalEntityStore store,
    String company,
    String role,
  ) {
    final rows = store
        .list('ledger_account')
        .where(
          (r) =>
              (r['_company'] ?? r['company_id']) == company &&
              r['role'] == role,
        )
        .toList();
    return rows.length == 1
        ? '${rows.single['name_ar'] ?? rows.single['code']}'
        : 'حساب غير مهيأ';
  }

  /// بيان تلقائي من تفاصيل العملية — لا يُكتب يدوياً ولا نص عام.
  static String memo({
    required String sourceRole,
    required String payee,
    required String reference,
    required String currency,
    required int amountMinor,
    int digits = 0,
    String? sourceName,
  }) {
    final who = payee.trim().isEmpty ? 'مستفيد نقدي' : payee.trim();
    final label = sourceName ?? roleLabel(sourceRole);
    final ref = reference.trim().isEmpty ? '' : ' · مرجع $reference';
    return 'صرف إلى $who من $label$ref — ${FinancialNumbers.formatMinor(amountMinor, digits)} $currency';
  }

  static String roleLabel(String role) => switch (role) {
    ChartRole.cashDrawer => 'الصندوق النقدي',
    ChartRole.bank1 => 'بنك رقم 1',
    ChartRole.bank2 => 'بنك رقم 2',
    ChartRole.wallet1 => 'محفظة رقم 1',
    ChartRole.wallet2 => 'محفظة رقم 2',
    ChartRole.wallet3 => 'محفظة رقم 3',
    ChartRole.codCollection => 'تحصيل الدفع عند التسليم',
    _ => role,
  };
}

/// رقم المرجع يُحفظ مختصراً (≤12 حرفاً/رقماً) لتوفير مساحة ورقة الطباعة.
String _alaberShortReference(String raw) {
  final text = raw.trim();
  return text.length <= 12 ? text : text.substring(0, 12);
}

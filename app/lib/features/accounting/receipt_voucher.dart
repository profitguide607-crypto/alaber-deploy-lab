import 'receipt_register.dart';
import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/formatting/financial_numbers.dart';
import '../../features/catalog/engine/catalog_stock.dart';
import 'default_chart_of_accounts.dart';
import 'local_journal.dart';
import 'local_sales_accounting.dart';

/// سند قبض متقدم: تحصيل مستقل إلى بنك أو محفظة أو صندوق أو عهدة محصل،
/// بعملته وتاريخه، مع قيد مزدوج متوازن. لا يحوّل عملة أي فاتورة.
class ReceiptVoucherService {
  ReceiptVoucherService(this.store);
  final LocalEntityStore store;
  static const String docType = 'receipt_voucher';

  static const List<String> destinationRoles = <String>[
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
    String destinationRole = ChartRole.cashDrawer,
    String? collectorRole,
    String payerName = '',
    String reference = '',
    String? customerId,
    String counterpartyRole = ChartRole.customerCredits,
    String? counterpartyAccountCode,
  }) {
    if (operationId.trim().isEmpty) throw StateError('operation_required');
    if (amountMinor <= 0) throw StateError('voucher_amount_invalid');
    if (currency.trim().isEmpty) throw StateError('currency_required');
    final id = '$company:$operationId';
    final shortReference = _alaberShortReference(reference);
    final existing = store.get(docType, id);
    if (existing != null) {
      if (counterpartyAccountCode != null &&
          existing['counterparty_account'] != counterpartyAccountCode) {
        throw StateError('idempotency_conflict');
      }
      if (existing['source'] == 'invoice') {
        throw StateError('receipt_source_conflict');
      }
      if (existing['amount_minor'] != amountMinor ||
          existing['currency'] != currency ||
          existing['destination_role'] != (collectorRole ?? destinationRole) ||
          existing['payer_name'] != payerName.trim() ||
          existing['reference'] != shortReference ||
          existing['at'] != at.toUtc().toIso8601String() ||
          existing['customer_id'] != (customerId ?? '') ||
          (counterpartyAccountCode == null &&
              (existing['counterparty_role'] ?? ChartRole.receivableGeneral) !=
                  counterpartyRole)) {
        throw StateError('idempotency_conflict');
      }
      return existing;
    }
    final unit = store.get('currency', currency);
    if (unit == null) throw StateError('currency_required');
    final digits = (unit['minor_unit'] as num?)?.toInt();
    if (digits == null ||
        digits < 0 ||
        digits > 4 ||
        amountMinor > 9007199254740991) {
      throw StateError('voucher_amount_invalid');
    }

    final debitRole = collectorRole ?? destinationRole;
    if (!destinationRoles.contains(debitRole) &&
        !debitRole.startsWith('collector_')) {
      throw StateError('voucher_destination_invalid');
    }
    final debit = _postingCode(company, debitRole, currency);
    if (debit == null) throw StateError('voucher_ledger_required');
    final options = counterpartyAccounts(company, currency)
        .where(
          (r) => counterpartyAccountCode != null
              ? r['code'] == counterpartyAccountCode
              : r['role'] == counterpartyRole,
        )
        .toList();
    final credit = options.length == 1 ? '${options.single['code']}' : null;
    if (credit == null) throw StateError('voucher_ledger_required');

    final memo = ReceiptVoucherService.memo(
      debitRole: debitRole,
      payer: payerName,
      reference: shortReference,
      currency: currency,
      amountMinor: amountMinor,
      digits: digits,
      destinationName: accountLabel(store, company, debitRole),
    );
    final entry = JournalEntry(
      id: 'voucher:$company:$operationId',
      companyId: company,
      currency: currency,
      memo: memo,
      bookedAt: at.toUtc(),
      lines: <JournalLine>[
        JournalLine(account: debit, debit: amountMinor, memo: memo),
        JournalLine(account: credit, credit: amountMinor, memo: memo),
      ],
    );
    if (!entry.isBalanced) throw StateError('unbalanced_journal');
    final row = <String, dynamic>{
      'id': operationId,
      'company_id': company,
      '_company': company,
      'voucher_number': 'RV-$operationId',
      'amount_minor': amountMinor,
      'currency': currency,
      'at': at.toUtc().toIso8601String(),
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'minor_unit': digits,
      'settlement_status': 'administrative',
      'counterparty_role': '${options.single['role'] ?? ''}',
      'counterparty_account': credit,
      'destination_role': debitRole,
      'destination_account': debit,
      'destination_label': accountLabel(store, company, debitRole),
      'collector_role': collectorRole ?? '',
      'payer_name': payerName.trim(),
      'reference': shortReference,
      'customer_id': customerId ?? '',
      'actor_id': actor,
      'memo': memo,
    };
    late Map<String, dynamic> registered;
    store.database.transaction(() {
      LocalSalesAccounting(store).post(entry, customer: customerId);
      registered = ReceiptRegister(store).record(
        company: company,
        operationId: operationId,
        journalId: entry.id,
        source: 'administrative',
        data: row,
        at: at,
      );
      store.put(
        type: 'audit_event',
        id: 'voucher:$company:$operationId',
        payload: <String, dynamic>{
          'actor_id': actor,
          'company_id': company,
          'action': 'receipt_voucher',
          'amount_minor': amountMinor,
          'currency': currency,
          'at': at.toUtc().toIso8601String(),
        },
      );
    });
    return registered;
  }

  /// سند قبض متعدد الدائنين: عدّة حسابات دائن/مدين من دليل الحسابات،
  /// والوجهة النقدية مدينة تلقائياً بالفرق — عكس سند الصرف تماماً.
  /// الموازنة الإجمالية إلزامية (مجموع الدائن = مجموع المدين).
  Map<String, dynamic> postLines({
    required String company,
    required String operationId,
    required String currency,
    required DateTime at,
    required String actor,
    String destinationRole = ChartRole.cashDrawer,
    String? collectorRole,
    String payerName = '',
    String reference = '',
    String? customerId,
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
    final debitRole = collectorRole ?? destinationRole;
    if (!destinationRoles.contains(debitRole) &&
        !debitRole.startsWith('collector_')) {
      throw StateError('voucher_destination_invalid');
    }
    // مدين إلزامي: الوجهة النقدية من دليل الحسابات (أصل نقدي).
    final debit = _postingCode(company, debitRole, currency);
    if (debit == null) throw StateError('voucher_ledger_required');

    // سطور الأطراف: كل حساب تحليلي نشط مسموح بعملة السند.
    final journalLines = <JournalLine>[];
    var totalDebit = 0, totalCredit = 0;
    for (final (side, code, amount) in lines) {
      if (amount <= 0) throw StateError('voucher_amount_invalid');
      if (!_validCode(company, code, currency)) {
        throw StateError('voucher_account_invalid: $code');
      }
      if (side == 'credit') {
        totalCredit += amount;
        journalLines.add(JournalLine(account: code, credit: amount));
      } else if (side == 'debit') {
        totalDebit += amount;
        journalLines.add(JournalLine(account: code, debit: amount));
      } else {
        throw StateError('voucher_side_invalid');
      }
    }
    // الوجهة النقدية مدينة بالفرق (عكس الصرف).
    final sourceDebit = totalCredit - totalDebit;
    if (sourceDebit <= 0) throw StateError('receipt_lines_unbalanced');
    journalLines.add(JournalLine(account: debit, debit: sourceDebit));
    totalDebit += sourceDebit;
    if (totalDebit != totalCredit) {
      throw StateError('receipt_lines_unbalanced');
    }
    final memo = ReceiptVoucherService.memo(
      debitRole: debitRole,
      payer: payerName,
      reference: shortReference,
      currency: currency,
      amountMinor: totalDebit,
      digits: digits,
      destinationName: accountLabel(store, company, debitRole),
    );
    final entry = JournalEntry(
      id: 'voucher:$company:$operationId',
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
      'voucher_number': 'RV-$operationId',
      'amount_minor': totalDebit,
      'currency': currency,
      'at': at.toUtc().toIso8601String(),
      'minor_unit': digits,
      'destination_role': debitRole,
      'destination_account': debit,
      'destination_label': accountLabel(store, company, debitRole),
      'collector_role': collectorRole ?? '',
      'payer_name': payerName.trim(),
      'reference': shortReference,
      'customer_id': customerId ?? '',
      'actor_id': actor,
      'memo': memo,
      'lines_count': journalLines.length,
      // التوافق: المسار أحادي الدائن يحفظ حساب الطرف صراحةً.
      'counterparty_account': lines.length == 1 && lines.first.$1 == 'credit'
          ? lines.first.$2
          : null,
      'counterparty_role': '',
      'settlement_status': 'administrative',
    };
    late Map<String, dynamic> registered;
    store.database.transaction(() {
      LocalSalesAccounting(store).post(entry, customer: customerId);
      registered = ReceiptRegister(store).record(
        company: company,
        operationId: operationId,
        journalId: entry.id,
        source: 'administrative',
        data: row,
        at: at,
      );
      store.put(
        type: 'audit_event',
        id: 'voucher:$company:$operationId',
        payload: <String, dynamic>{
          'actor_id': actor,
          'company_id': company,
          'action': 'receipt_voucher',
          'amount_minor': totalDebit,
          'currency': currency,
          'at': at.toUtc().toIso8601String(),
        },
      );
    });
    return registered;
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

  List<Map<String, dynamic>> counterpartyAccounts(
    String company,
    String currency,
  ) => store
      .list('ledger_account')
      .where(
        (r) =>
            (r['_company'] ?? r['company_id']) == company &&
            (r['is_posting'] == 1 || r['is_posting'] == true) &&
            (r['is_active'] == 1 || r['is_active'] == true) &&
            ('${r['currencies'] ?? r['currency']}'
                .split(RegExp(r'[^A-Z]+'))
                .contains(currency)) &&
            ({
                  'liability',
                  'equity',
                  'income',
                  'revenue',
                }.contains(r['account_type']) ||
                r['role'] == ChartRole.receivableGeneral ||
                '${r['role']}'.startsWith('customer_')) &&
            !destinationRoles.contains(r['role']) &&
            !'${r['role']}'.startsWith('collector_'),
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

  String? _postingCode(String company, String role, String currency) {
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
    required String debitRole,
    required String payer,
    required String reference,
    required String currency,
    required int amountMinor,
    int digits = 0,
    String? destinationName,
  }) {
    final who = payer.trim().isEmpty ? 'عميل نقدي' : payer.trim();
    final label = destinationName ?? roleLabel(debitRole);
    final ref = reference.trim().isEmpty ? '' : ' · مرجع $reference';
    return 'قبض من $who إلى $label$ref — ${FinancialNumbers.formatMinor(amountMinor, digits)} $currency';
  }

  static String roleLabel(String role) => switch (role) {
    ChartRole.cashDrawer => 'الصندوق النقدي',
    ChartRole.bank1 => 'بنك رقم 1',
    ChartRole.bank2 => 'بنك رقم 2',
    ChartRole.wallet1 => 'محفظة رقم 1',
    ChartRole.wallet2 => 'محفظة رقم 2',
    ChartRole.wallet3 => 'محفظة رقم 3',
    ChartRole.codCollection => 'تحصيل الدفع عند التسليم',
    _ when role.startsWith('collector_') =>
      'عهدة محصل رقم ${role.split('_').last}',
    _ => role,
  };
}

/// أدوات قراءة القيود لعرضها ببيان مفهوم داخل شاشة اليومية.
abstract final class JournalReader {
  static List<Map<String, dynamic>> entries(
    LocalEntityStore store,
    String company,
  ) {
    final rows = store
        .list(StockBook.journalType)
        .where((r) => (r['company_id'] ?? r['_company']) == company)
        .toList();
    rows.sort(
      (a, b) => '${b['booked_at'] ?? ''}'.compareTo('${a['booked_at'] ?? ''}'),
    );
    return rows;
  }

  /// البيان: يُستخدم نص القيد إن كان وصفياً، وإلا يُشتق من نوع العملية.
  static String describe(Map<String, dynamic> entry) {
    final memo = '${entry['memo'] ?? ''}'.trim();
    final id = '${entry['id'] ?? ''}';
    final kind = id.contains(':') ? id.split(':').first : id;
    final prefix = switch (kind) {
      'sale' => 'فاتورة بيع',
      'payment' => 'تحصيل دفعة',
      'void' => 'إلغاء فاتورة',
      'voucher' => 'سند قبض',
      'purchase' => 'فاتورة مشتريات',
      'return' => 'مرتجع',
      'adjust' => 'قيد تسوية',
      _ => 'قيد يومية',
    };
    if (memo.isEmpty || memo == 'قيد') return '$prefix — ${_reference(id)}';
    return memo;
  }

  /// نوع العملية في تصفية اليومية.
  static String kindOf(Map<String, dynamic> entry) {
    final id = '${entry['id'] ?? ''}';
    return id.contains(':') ? id.split(':').first : id;
  }

  static const Map<String, String> kindLabels = <String, String>{
    'sale': 'مبيعات',
    'payment': 'تحصيل',
    'void': 'إلغاء',
    'voucher': 'سندات قبض',
    'purchase': 'مشتريات',
    'return': 'مرتجعات',
    'adjust': 'تسويات',
  };

  static String _reference(String id) {
    final parts = id.split(':');
    if (parts.length < 3) return '';
    return '· ${parts.last}';
  }
}

/// رقم المرجع يُحفظ مختصراً (≤12 حرفاً/رقماً) لتوفير مساحة ورقة الطباعة.
String _alaberShortReference(String raw) {
  final text = raw.trim();
  return text.length <= 12 ? text : text.substring(0, 12);
}

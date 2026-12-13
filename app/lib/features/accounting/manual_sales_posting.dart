import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../catalog/engine/catalog_stock.dart';
import 'default_chart_of_accounts.dart';
import 'local_journal.dart';
import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';

part 'manual_sales_posting_docs.dart';

/// فلسفة فاتورة المشتريات (`PurchasePostingEngine`) مطبّقة على البيع اليدوي:
/// قيد وظيفي واحد متوازن لكل مستند، حركة مخزون مرتبطة به، ودفتر عميل —
/// بلا قيد ثانٍ ولا قاعدة تقييم مصطنعة. الترحيل محلي دائم لا يحجبه الإرسال.
class SalesPostingEngine {
  SalesPostingEngine(this.store);
  final LocalEntityStore store;
  static const invoiceType = 'manual_sales_posting';
  static const returnType = 'manual_sales_return';
  static const customerLedgerType = 'customer_sales_ledger_entry';
  static const contract = 'manual_sales_v1';

  SalesAccounts accountsFor(String companyId) => SalesAccounts(
    inventory: _role(companyId, ChartRole.inventoryMain, 'asset'),
    outputTax: _role(companyId, ChartRole.taxSales, 'liability'),
    revenue: _role(companyId, ChartRole.revenueStore, 'revenue'),
    cogs: _role(companyId, ChartRole.cogs, 'expense'),
    salesReturns: _role(companyId, ChartRole.salesReturns, 'revenue'),
    receivable: _role(companyId, ChartRole.receivableGeneral, 'asset'),
    cashOrBank: _optionalRole(companyId, ChartRole.cashDrawer, 'asset'),
  );

  String functionalCurrency(String companyId) => _base(companyId);

  String _cashAccount(SalesAccounts acc) {
    if (acc.cashOrBank.isEmpty) {
      throw StateError('sales_account_requires_configuration');
    }
    return acc.cashOrBank;
  }

  void _journal(JournalEntry entry) => _write(StockBook.journalType, entry.id, {
    'id': entry.id,
    'company_id': entry.companyId,
    'currency': entry.currency,
    'memo': entry.memo,
    'booked_at': entry.bookedAt.toIso8601String(),
    'total_debit': entry.totalDebit,
    'total_credit': entry.totalCredit,
    'lines': [
      for (final line in entry.lines)
        {
          'account': line.account,
          'debit': line.debit,
          'credit': line.credit,
          'memo': line.memo,
        },
    ],
    'immutable': true,
    'posting_contract': contract,
  });

  void _write(String type, String id, Map<String, dynamic> payload) {
    if (store.get(type, id) != null ||
        store.database.hasOutstandingSyncOperation(type, id)) {
      throw StateError('sales_evidence_collision');
    }
    store.put(type: type, id: id, payload: payload);
  }

  void _validateEntry(JournalEntry entry) {
    final base = _base(entry.companyId);
    if (!entry.isBalanced ||
        entry.currency != base ||
        entry.totalDebit <= 0 ||
        entry.totalDebit > 9007199254740991) {
      throw StateError('sales_entry_unbalanced');
    }
    for (final line in entry.lines) {
      if (line.debit > 0 && line.credit > 0) {
        throw StateError('sales_line_invalid');
      }
      _account(entry.companyId, line.account, base);
    }
  }

  void _validateLines(
    String company,
    String warehouseId,
    List<SalesLineInput> lines,
  ) {
    if (lines.isEmpty || lines.length > 100) {
      throw StateError('sales_lines_required');
    }
    final seen = <String>{};
    for (final line in lines) {
      if (line.productId.isEmpty ||
          !seen.add(line.productId) ||
          line.quantity <= 0 ||
          line.quantity > 1000000 ||
          line.unitCost < 0 ||
          line.discountBp < 0 ||
          line.discountBp > 10000 ||
          line.taxBp < 0 ||
          line.taxBp > 10000 ||
          line.net <= 0) {
        throw StateError('sales_line_invalid');
      }
      final p = store.get('product', line.productId);
      if (p == null ||
          p['company_id'] != company ||
          (p['warehouse_id'] != null && p['warehouse_id'] != warehouseId)) {
        throw StateError('sales_product_scope_invalid');
      }
    }
  }

  int _share(int value, int before, int quantity, int total) {
    if (before < 0 || quantity <= 0 || before + quantity > total || total <= 0) {
      throw StateError('sales_return_quantity_invalid');
    }
    final v = BigInt.from(value), d = BigInt.from(total);
    return _safe(
      v * BigInt.from(before + quantity) ~/ d - v * BigInt.from(before) ~/ d,
    );
  }

  List<Map<String, dynamic>> _rows(Object? raw) {
    if (raw is! List || raw.any((r) => r is! Map)) {
      throw StateError('sales_history_requires_review');
    }
    return raw.map((r) => Map<String, dynamic>.from(r as Map)).toList();
  }

  String _hash(List<Object?> parts) =>
      sha256.convert(utf8.encode(jsonEncode(parts))).toString();

  int _integer(Object? value) => value is int
      ? value
      : int.tryParse('$value') ??
            (throw StateError('sales_history_requires_review'));

  int _safe(BigInt value) {
    if (value < BigInt.zero || value > BigInt.from(9007199254740991)) {
      throw StateError('sales_amount_out_of_range');
    }
    return value.toInt();
  }

  int _convert(int value, Map<String, dynamic> quote) {
    final n = BigInt.from(_integer(quote['numerator']));
    final d = BigInt.from(_integer(quote['denominator']));
    if (n == BigInt.zero || d == BigInt.zero) {
      throw StateError('sales_rate_evidence_invalid');
    }
    return _safe((BigInt.from(value) * n + d ~/ BigInt.two) ~/ d);
  }

  String _base(String company) {
    final c = store.get('company', company);
    final config = store.get('company_currency', company);
    if (c == null ||
        !(c['local_only'] == true || c['local_only'] == 1) ||
        c['is_active'] == false ||
        c['is_active'] == 0) {
      throw StateError('sales_local_company_required');
    }
    final code = '${c['functional_currency'] ?? c['currency'] ?? ''}';
    final other = config?['functional_currency'] ?? config?['functionalCurrency'];
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(code) ||
        (other != null && other != code)) {
      throw StateError('sales_functional_currency_required');
    }
    _digits(code);
    return code;
  }

  int _digits(String code) {
    final rows = store
        .list('currency')
        .where(
          (r) =>
              (r['code'] ?? r['id']) == code &&
              r['is_active'] != 0 &&
              r['is_active'] != false,
        )
        .toList();
    if (rows.length != 1 || rows.single['minor_unit'] is! int) {
      throw StateError('sales_currency_precision_required');
    }
    final d = rows.single['minor_unit'] as int;
    if (d < 0 || d > 4) throw StateError('sales_currency_precision_required');
    return d;
  }

  Map<String, dynamic> _quote(String company, String code, int micro) {
    final base = _base(company);
    final fromDigits = _digits(code), toDigits = _digits(base);
    if (micro <= 0 || micro > 9007199254740991) {
      throw StateError('sales_rate_invalid');
    }
    if (code == base) {
      if (micro != 1000000) {
        throw StateError('sales_functional_rate_must_be_one');
      }
      return {
        'from_currency': code,
        'to_currency': base,
        'numerator': 1,
        'denominator': 1,
        'rate_micro_display': micro,
        'rounding': 'line_component_half_up',
      };
    }
    final r = approvedRate(store, company, code, base);
    if (r == null) throw StateError('approved_exchange_rate_required');
    final numerator = _integer(r['numerator']),
        denominator = _integer(r['denominator']);
    if (numerator == 0 || denominator == 0) {
      throw StateError('sales_rate_evidence_invalid');
    }
    final expected =
        (BigInt.from(numerator) * BigInt.from(1000000) +
            BigInt.from(denominator ~/ 2)) ~/
        BigInt.from(denominator);
    if (BigInt.from(micro) != expected) {
      throw StateError('sales_rate_not_approved');
    }
    var n = BigInt.from(numerator) * BigInt.from(10).pow(toDigits);
    var d = BigInt.from(denominator) * BigInt.from(10).pow(fromDigits);
    final gcd = n.gcd(d);
    n ~/= gcd;
    d ~/= gcd;
    return {
      'from_currency': code,
      'to_currency': base,
      'numerator': _safe(n),
      'denominator': _safe(d),
      'rate_micro_display': micro,
      'rounding': 'line_component_half_up',
    };
  }

  Map<String, dynamic> _account(String company, String code, String currency) {
    final rows = store
        .list('ledger_account')
        .where(
          (r) =>
              (r['_company'] ?? r['company_id']) == company &&
              r['code'] == code &&
              (r['is_active'] == true || r['is_active'] == 1) &&
              (r['is_posting'] == true || r['is_posting'] == 1) &&
              '${r['currencies'] ?? r['supported_currencies'] ?? r['currency'] ?? ''}'
                  .split(RegExp(r'[^A-Z]+'))
                  .contains(currency),
        )
        .toList();
    if (rows.length != 1) {
      throw StateError('sales_account_requires_configuration');
    }
    return rows.single;
  }

  String _optionalRole(String company, String role, String type) {
    final rows = store
        .list('ledger_account')
        .where(
          (r) =>
              (r['_company'] ?? r['company_id']) == company &&
              r['role'] == role &&
              r['account_type'] == type &&
              (r['is_active'] == true || r['is_active'] == 1) &&
              (r['is_posting'] == true || r['is_posting'] == 1),
        )
        .toList();
    return rows.length == 1 ? '${rows.single['code']}' : '';
  }

  String _role(String company, String role, String type) {
    final code = _optionalRole(company, role, type);
    if (code.isEmpty) {
      throw StateError('sales_account_requires_configuration');
    }
    _account(company, code, _base(company));
    return code;
  }
}

/// أحدث سعر صرف معتمد محلياً لعملة مقابل عملة الأساس — بلا قراءة شبكة.
Map<String, dynamic>? approvedRate(
  LocalEntityStore store,
  String company,
  String code,
  String base,
) {
  final rates = store
      .list('exchange_rate')
      .where(
        (r) =>
            (r['_company'] ?? r['company_id'] ?? r['companyId']) == company &&
            r['currency'] == code &&
            r['base_currency'] == base &&
            r['approval_status'] == 'approved' &&
            r['approval_scope'] == 'local_company_manager' &&
            '${r['approved_by'] ?? ''}'.isNotEmpty &&
            r['local_pending'] != true &&
            r['sync_status'] != 'pending' &&
            DateTime.tryParse('${r['validFrom'] ?? r['valid_from']}') != null,
      )
      .toList()
    ..sort(
      (a, b) => DateTime.parse('${b['validFrom'] ?? b['valid_from']}').compareTo(
        DateTime.parse('${a['validFrom'] ?? a['valid_from']}'),
      ),
    );
  return rates.isEmpty ? null : rates.first;
}

int saleSafe(BigInt value) {
  if (value < BigInt.zero || value > BigInt.from(9007199254740991)) {
    throw StateError('sales_amount_out_of_range');
  }
  return value.toInt();
}

class SalesAccounts {
  const SalesAccounts({
    required this.inventory,
    required this.outputTax,
    required this.revenue,
    required this.cogs,
    required this.salesReturns,
    required this.receivable,
    required this.cashOrBank,
  });
  final String inventory, outputTax, revenue, cogs, salesReturns, receivable;
  final String cashOrBank;
}

/// بند فاتورة مبيعات: القيم بوحدات صغرى لعملة الفاتورة. taxBp نقطة أساس.
class SalesLineInput {
  const SalesLineInput({
    required this.productId,
    required this.quantity,
    required this.unitCost,
    this.discountBp = 0,
    this.taxBp = 0,
  });
  final String productId;
  final int quantity, unitCost, discountBp, taxBp;

  int get gross => saleSafe(BigInt.from(quantity) * BigInt.from(unitCost));
  int get discount => saleSafe(
    BigInt.from(gross) * BigInt.from(discountBp) ~/ BigInt.from(10000),
  );
  int get net => saleSafe(BigInt.from(gross) - BigInt.from(discount));
  int get tax => saleSafe(
    (BigInt.from(net) * BigInt.from(taxBp) + BigInt.from(5000)) ~/
        BigInt.from(10000),
  );
  int get total => saleSafe(BigInt.from(net) + BigInt.from(tax));
  Map<String, dynamic> toJson() => {
    'product_id': productId,
    'quantity': quantity,
    'unit_cost': unitCost,
    // R173: الخصم يُحفظ فقط عند وجوده حتى لا يتغيّر بصمة الطلب (request_hash)
    // للفواتير القديمة المسجّلة بدون خصم (إعادة التشغيل تبقى متوافقة).
    if (discountBp != 0) 'discount_bp': discountBp,
    'tax_bp': taxBp,
    'net_minor': net,
    'tax_minor': tax,
    'total_minor': total,
  };
}

class _PreparedSale {
  const _PreparedSale({
    required this.snapshots,
    required this.subtotal,
    required this.tax,
    required this.total,
    required this.netBase,
    required this.taxBase,
    required this.costBase,
    required this.totalBase,
  });
  final List<Map<String, dynamic>> snapshots;
  final int subtotal, tax, total, netBase, taxBase, costBase, totalBase;
}

/// نتيجة ترحيل مستند مبيعات: قيد واحد وظيفي وقيم المستند بعملته.
class SalesPosting {
  const SalesPosting({
    required this.invoiceId,
    required this.entry,
    required this.subtotal,
    required this.tax,
    required this.total,
    required this.totalBase,
  });
  final String invoiceId;
  final JournalEntry entry;
  final int subtotal, tax, total, totalBase;
  String get currency => entry.currency;
}

class SalesInvoiceLineView {
  const SalesInvoiceLineView({
    required this.productId,
    required this.invoiced,
    required this.remaining,
    required this.unitCost,
    required this.taxBp,
  });
  final String productId;
  final int invoiced, remaining, unitCost, taxBp;
}

class SalesInvoiceView {
  const SalesInvoiceView({
    required this.invoiceId,
    required this.customerId,
    required this.warehouseId,
    required this.currency,
    required this.cash,
    required this.lines,
    this.customerName,
  });
  final String invoiceId, customerId, warehouseId, currency;
  final String? customerName;
  final bool cash;
  final List<SalesInvoiceLineView> lines;
}

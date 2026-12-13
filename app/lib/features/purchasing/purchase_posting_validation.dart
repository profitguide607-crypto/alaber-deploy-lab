part of 'purchase_posting.dart';

extension _PurchaseValidation on PurchasePostingEngine {
  static final _maximum = BigInt.from(9007199254740991);
  int _safe(BigInt value) {
    if (value < BigInt.zero || value > _maximum) {
      throw StateError('purchase_amount_out_of_range');
    }
    return value.toInt();
  }

  int _integer(Object? value) {
    if (value is! int) throw StateError('purchase_integer_required');
    return _safe(BigInt.from(value));
  }

  int _sum(List<Map<String, dynamic>> lines, String key) => _safe(
    lines.fold(
      BigInt.zero,
      (sum, line) => sum + BigInt.from(_integer(line[key])),
    ),
  );

  String _base(String company) {
    final c = store.get('company', company);
    final config = store.get('company_currency', company);
    if (c == null ||
        !(c['local_only'] == true || c['local_only'] == 1) ||
        c['is_active'] == false ||
        c['is_active'] == 0) {
      throw StateError('purchase_local_company_required');
    }
    final code = '${c['functional_currency'] ?? c['currency'] ?? ''}';
    final other =
        config?['functional_currency'] ?? config?['functionalCurrency'];
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(code) ||
        (other != null && other != code)) {
      throw StateError('purchase_functional_currency_required');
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
      throw StateError('currency_precision_required');
    }
    final d = rows.single['minor_unit'] as int;
    if (d < 0 || d > 4) throw StateError('currency_precision_required');
    return d;
  }

  Map<String, dynamic> _quote(
    String company,
    String code,
    int micro,
    DateTime at,
  ) {
    final base = _base(company),
        fromDigits = _digits(code),
        toDigits = _digits(base);
    if (micro <= 0 ||
        micro > 9007199254740991 ||
        at.isAfter(DateTime.now().toUtc())) {
      throw StateError('purchase_rate_invalid');
    }
    var n = BigInt.one, d = BigInt.one;
    String? rateId, validFrom;
    if (code != base) {
      final rates =
          store
              .list('exchange_rate')
              .where(
                (r) =>
                    (r['_company'] ?? r['company_id'] ?? r['companyId']) ==
                        company &&
                    r['currency'] == code &&
                    r['base_currency'] == base &&
                    r['approval_status'] == 'approved' &&
                    r['approval_scope'] == 'local_company_manager' &&
                    '${r['approved_by'] ?? ''}'.isNotEmpty &&
                    r['local_pending'] != true &&
                    r['sync_status'] != 'pending' &&
                    DateTime.tryParse('${r['validFrom'] ?? r['valid_from']}') !=
                        null &&
                    !DateTime.parse('${r['validFrom'] ?? r['valid_from']}')
                        .toUtc()
                        .isAfter(at),
              )
              .toList()
            ..sort(
              (a, b) => DateTime.parse('${b['validFrom'] ?? b['valid_from']}')
                  .compareTo(
                    DateTime.parse('${a['validFrom'] ?? a['valid_from']}'),
                  ),
            );
      if (rates.isEmpty) throw StateError('approved_exchange_rate_required');
      final r = rates.first;
      final numerator = _integer(r['numerator']),
          denominator = _integer(r['denominator']);
      if (numerator == 0 ||
          denominator == 0 ||
          (rates.length > 1 &&
              (r['validFrom'] ?? r['valid_from']) ==
                  (rates[1]['validFrom'] ?? rates[1]['valid_from']))) {
        throw StateError('purchase_rate_evidence_invalid');
      }
      final expected =
          (BigInt.from(numerator) * BigInt.from(1000000) +
              BigInt.from(denominator ~/ 2)) ~/
          BigInt.from(denominator);
      if (BigInt.from(micro) != expected) {
        throw StateError('purchase_rate_not_approved');
      }
      n = BigInt.from(numerator) * BigInt.from(10).pow(toDigits);
      d = BigInt.from(denominator) * BigInt.from(10).pow(fromDigits);
      final gcd = n.gcd(d);
      n ~/= gcd;
      d ~/= gcd;
      rateId =
          '${r['id'] ?? '$company:$code:${r['validFrom'] ?? r['valid_from']}'}';
      validFrom = '${r['validFrom'] ?? r['valid_from']}';
    } else if (micro != 1000000) {
      throw StateError('purchase_functional_rate_must_be_one');
    }
    return {
      'from_currency': code,
      'to_currency': base,
      'numerator': _safe(n),
      'denominator': _safe(d),
      'from_minor_unit': fromDigits,
      'to_minor_unit': toDigits,
      'rate_micro_display': micro,
      'source_rate_id': rateId,
      'valid_from': validFrom,
      'as_of': at.toIso8601String(),
      'rounding': 'line_component_half_up',
    };
  }

  int _convert(int value, Map<String, dynamic> quote) {
    final n = BigInt.from(_integer(quote['numerator']));
    final d = BigInt.from(_integer(quote['denominator']));
    if (n == BigInt.zero || d == BigInt.zero) {
      throw StateError('purchase_rate_evidence_invalid');
    }
    return _safe((BigInt.from(value) * n + d ~/ BigInt.two) ~/ d);
  }

  Map<String, dynamic> _account(
    String company,
    String code,
    String currency, {
    String? type,
  }) {
    final rows = store
        .list('ledger_account')
        .where(
          (r) =>
              (r['_company'] ?? r['company_id']) == company &&
              r['code'] == code &&
              (r['is_active'] == true || r['is_active'] == 1) &&
              (r['is_posting'] == true || r['is_posting'] == 1) &&
              (type == null || r['account_type'] == type) &&
              '${r['currencies'] ?? r['supported_currencies'] ?? r['currency'] ?? ''}'
                  .split(RegExp(r'[^A-Z]+'))
                  .contains(currency),
        )
        .toList();
    if (rows.length != 1) {
      throw StateError('purchase_account_requires_configuration');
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
      throw StateError('purchase_account_requires_configuration');
    }
    _account(company, code, _base(company), type: type);
    return code;
  }

  void _paymentAccount(String company, String code, String currency) {
    final r = _account(company, code, currency, type: 'asset');
    final role = '${r['role']}';
    if (role != ChartRole.cashDrawer &&
        !role.startsWith('bank_') &&
        !role.startsWith('wallet_')) {
      throw StateError('purchase_payment_account_invalid');
    }
  }

  String _supplierAccount(String company, String? supplier, String fallback) {
    if (supplier == null) {
      return fallback; // Read-only draft before supplier selection.
    }
    final rows = store
        .list('supplier_partner')
        .where(
          (r) =>
              (r['_company'] ?? r['company_id']) == company &&
              r['id'] == supplier &&
              r['partner_type'] == 'supplier' &&
              r['approval_status'] == 'approved',
        )
        .toList();
    if (rows.length != 1) {
      throw StateError('purchase_approved_supplier_required');
    }
    final id =
        rows.single['payable_account_id'] ?? rows.single['ledger_account_id'];
    if (id == null) return fallback; // Existing general supplier control + analytic subledger.
    final row = store.get('ledger_account', '$id');
    if (row == null) throw StateError('purchase_supplier_account_invalid');
    _account(company, '${row['code']}', _base(company), type: 'liability');
    return '${row['code']}';
  }

  void _validateLines(String company, List<PurchaseLineInput> lines) {
    if (lines.isEmpty || lines.length > 100) {
      throw StateError('purchase_lines_required');
    }
    final seen = <String>{};
    for (final line in lines) {
      if (line.productId.isEmpty ||
          !seen.add(line.productId) ||
          line.quantity <= 0 ||
          line.quantity > 1000000 ||
          line.unitCost < 0 ||
          line.discount < 0 ||
          line.taxBp < 0 ||
          line.taxBp > 10000 ||
          line.net <= 0) {
        throw StateError('purchase_line_invalid');
      }
      final p = store.get('product', line.productId);
      if (p == null ||
          p['company_id'] != company ||
          (line.warehouseId != null && p['warehouse_id'] != line.warehouseId)) {
        throw StateError('purchase_product_scope_invalid');
      }
    }
  }

  void _validateEntry(JournalEntry entry) {
    if (!entry.isBalanced ||
        entry.currency != _base(entry.companyId) ||
        entry.totalDebit <= 0 ||
        entry.totalDebit > 9007199254740991) {
      throw StateError('purchase_entry_unbalanced');
    }
    for (final line in entry.lines) {
      _integer(line.debit);
      _integer(line.credit);
      if (line.debit > 0 && line.credit > 0) {
        throw StateError('purchase_line_invalid');
      }
      _account(entry.companyId, line.account, entry.currency);
    }
  }

  List<Map<String, dynamic>> _snapshots(
    List<PurchaseLineInput> lines,
    Map<String, dynamic> fx,
  ) => [
    for (final line in lines)
      {
        ...line.toJson(),
        'inventory_base_minor': _convert(line.net, fx),
        'tax_base_minor': _convert(line.tax, fx),
      },
  ];
  String _signature(
    String kind,
    String company,
    String supplier,
    String warehouse,
    String currency,
    List<PurchaseLineInput> lines,
    int rate,
    bool cash,
    String? payment,
    String? invoice,
  ) {
    final sorted = List<PurchaseLineInput>.of(lines)
      ..sort((a, b) => a.productId.compareTo(b.productId));
    return sha256
        .convert(
          utf8.encode(
            jsonEncode([
              PurchasePostingEngine.contract,
              kind,
              company,
              supplier,
              warehouse,
              currency,
              rate,
              cash,
              payment,
              invoice,
              [
                for (final l in sorted)
                  [
                    l.productId,
                    l.quantity,
                    if (kind == 'invoice') ...[l.unitCost, l.discount, l.taxBp],
                    l.warehouseId ?? warehouse,
                  ],
              ],
            ]),
          ),
        )
        .toString();
  }
}

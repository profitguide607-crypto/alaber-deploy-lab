/// Read-only statement over immutable journal evidence. A customer statement
/// must not silently omit malformed entries or display unverified header sums.
abstract final class CustomerStatementEvidence {
  static Map<String, dynamic> read({
    required List<Map<String, dynamic>> entries,
    required String company,
    required String customer,
    required String account,
    Set<String> additionalAccounts = const {},
    required DateTime from,
    required DateTime until,
  }) {
    if (company.isEmpty ||
        customer.isEmpty ||
        account.isEmpty ||
        !from.isBefore(until)) {
      throw StateError('customer_statement_scope_invalid');
    }
    final controlAccounts = {account, ...additionalAccounts};
    if (controlAccounts.any((code) => code.isEmpty)) {
      throw StateError('customer_statement_scope_invalid');
    }
    var opening = BigInt.zero, debit = BigInt.zero, credit = BigInt.zero;
    final rows = <Map<String, dynamic>>[], currencies = <String>{};
    final seen = <String>{};
    for (final entry in entries) {
      if (entry['company_id'] != company || entry['customer_id'] != customer) {
        continue;
      }
      final at = DateTime.tryParse('${entry['booked_at']}')?.toUtc();
      if (at == null) throw StateError('customer_statement_journal_invalid');
      if (!at.isBefore(until)) continue;
      final id = entry['id'],
          currency = entry['currency'],
          lines = entry['lines'];
      if (id is! String ||
          id.isEmpty ||
          !seen.add(id) ||
          currency is! String ||
          !RegExp(r'^[A-Z]{3}$').hasMatch(currency) ||
          entry['immutable'] != true ||
          (entry['status'] != null && entry['status'] != 'posted') ||
          lines is! List ||
          lines.length < 2) {
        throw StateError('customer_statement_journal_invalid');
      }
      var dr = BigInt.zero, cr = BigInt.zero;
      var customerDr = BigInt.zero, customerCr = BigInt.zero;
      var matches = false;
      for (final line in lines) {
        if (line is! Map ||
            line['account'] is! String ||
            (line['account'] as String).isEmpty) {
          throw StateError('customer_statement_journal_invalid');
        }
        final d = _number(line['debit']), c = _number(line['credit']);
        if (d < BigInt.zero ||
            c < BigInt.zero ||
            (d > BigInt.zero && c > BigInt.zero)) {
          throw StateError('customer_statement_journal_invalid');
        }
        dr += d;
        cr += c;
        if (controlAccounts.contains(line['account'])) {
          matches = true;
          customerDr += d;
          customerCr += c;
        }
      }
      if (dr != cr ||
          dr <= BigInt.zero ||
          dr != _number(entry['total_debit']) ||
          cr != _number(entry['total_credit'])) {
        throw StateError('customer_statement_journal_unbalanced');
      }
      if (!matches) continue;
      currencies.add(currency);
      if (at.isBefore(from)) {
        opening += customerDr - customerCr;
      } else {
        debit += customerDr;
        credit += customerCr;
        rows.add({
          'entry_number': id,
          'occurred_at': entry['booked_at'],
          'description': entry['memo'],
          'debit_minor': _safe(customerDr),
          'credit_minor': _safe(customerCr),
          'currency': currency,
        });
      }
    }
    if (currencies.length > 1) throw StateError('local_fx_rates_required');
    rows.sort((a, b) {
      final at = '${a['occurred_at']}'.compareTo('${b['occurred_at']}');
      return at == 0
          ? '${a['entry_number']}'.compareTo('${b['entry_number']}')
          : at;
    });
    return {
      'openingBalanceMinor': _safe(opening),
      'totalDebitMinor': _safe(debit),
      'totalCreditMinor': _safe(credit),
      'closingBalanceMinor': _safe(opening + debit - credit),
      'rows': rows,
      'currency': currencies.singleOrNull,
      'evidence_contract': 'immutable_customer_statement_v1',
      'customer_control_account': account,
      'customer_control_accounts': controlAccounts.toList()..sort(),
      'source_journal_count': seen.length,
      'control_reconciliation_accepted': false,
      'aging_accepted': false,
    };
  }

  static BigInt _number(Object? value) {
    if (value is! int || value.abs() > 9007199254740991) {
      throw StateError('customer_statement_amount_invalid');
    }
    return BigInt.from(value);
  }

  static int _safe(BigInt value) {
    if (value.abs() > BigInt.from(9007199254740991)) {
      throw StateError('customer_statement_amount_overflow');
    }
    return value.toInt();
  }
}

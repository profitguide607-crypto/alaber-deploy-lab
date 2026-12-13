/// Arithmetic over already verified fiscal balances, not a journal generator.
/// This never writes, closes a period or invents an opening balance.
abstract final class FiscalBalanceEvidence {
  static Map<String, dynamic> reconcile(List<Map<String, dynamic>> balances) {
    var opening = BigInt.zero, movement = BigInt.zero, closing = BigInt.zero;
    var income = BigInt.zero, assets = BigInt.zero, liabilities = BigInt.zero;
    var equity = BigInt.zero, cumulativeIncome = BigInt.zero;
    final priorIncomeAccounts = <String>[];
    final seen = <String>{};
    for (final row in balances) {
      final code = '${row['account'] ?? ''}', type = '${row['type']}';
      if (code.isEmpty ||
          !seen.add(code) ||
          ![
            'asset',
            'liability',
            'equity',
            'revenue',
            'expense',
          ].contains(type)) {
        throw StateError('fiscal_balance_evidence_invalid');
      }
      final before = _integer(row['opening_debit_minus_credit_minor']);
      final delta = _integer(row['movement_debit_minus_credit_minor']);
      final after = _integer(row['closing_debit_minus_credit_minor']);
      if (before + delta != after) {
        throw StateError('fiscal_balance_continuity_invalid');
      }
      opening += before;
      movement += delta;
      closing += after;
      if (type == 'revenue' || type == 'expense') {
        income -= delta;
        cumulativeIncome -= after;
        if (before != BigInt.zero) priorIncomeAccounts.add(code);
      } else if (type == 'asset') {
        assets += after;
      } else if (type == 'liability') {
        liabilities -= after;
      } else {
        equity -= after;
      }
    }
    final difference = assets - liabilities - equity - cumulativeIncome;
    final balanced =
        opening == BigInt.zero &&
        movement == BigInt.zero &&
        closing == BigInt.zero &&
        difference == BigInt.zero;
    return {
      'contract': 'fiscal_balance_continuity_v1',
      'opening_net_minor': _safe(opening),
      'movement_net_minor': _safe(movement),
      'closing_net_minor': _safe(closing),
      'period_income_minor': _safe(income),
      'unclosed_cumulative_income_minor': _safe(cumulativeIncome),
      'assets_minor': _safe(assets), 'liabilities_minor': _safe(liabilities),
      'posted_equity_minor': _safe(equity),
      'balance_sheet_difference_minor': _safe(difference),
      // Keep the gross list, even if prior profit/loss net to zero.
      'prior_income_accounts_requiring_close_evidence': priorIncomeAccounts
        ..sort(),
      'all_arithmetic_balanced': balanced,
      'opening_document_verified': false,
      'annual_close_verified': false,
    };
  }

  static BigInt _integer(Object? value) {
    if (value is! int || value.abs() > 9007199254740991) {
      throw StateError('fiscal_balance_amount_invalid');
    }
    return BigInt.from(value);
  }

  static int _safe(BigInt value) {
    if (value.abs() > BigInt.from(9007199254740991)) {
      throw StateError('fiscal_balance_amount_overflow');
    }
    return value.toInt();
  }
}

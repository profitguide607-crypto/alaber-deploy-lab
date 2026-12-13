/// Pure closing arithmetic. This does not execute a year close or manufacture
/// FX evidence. A cumulative opening snapshot is not reposted to the ledger.
abstract final class FiscalClosePlan {
  static Map<String, dynamic> build(
    Map<String, dynamic> review,
    String retained,
  ) {
    if (retained.isEmpty ||
        review['source_journal_count'] is! int ||
        (review['source_journal_count'] as int) <= 0) {
      throw StateError('fiscal_close_source_required');
    }
    final blockers = (review['blockers'] as List)
        .where((b) => b != 'annual_close_open_rollforward_not_UI_accepted')
        .toList();
    if (blockers.isNotEmpty) throw StateError('fiscal_close_blockers_remain');
    final lines = <Map<String, dynamic>>[];
    final balances = <String, int>{};
    var income = BigInt.zero;
    int number(Object? value) {
      if (value is! int || value.abs() > 9007199254740991) {
        throw StateError('fiscal_close_amount_invalid');
      }
      return value;
    }

    final seen = <String>{};
    for (final raw in review['balances'] as List) {
      final row = Map<String, dynamic>.from(raw as Map);
      final code = '${row['account']}';
      if (code.isEmpty || !seen.add(code)) {
        throw StateError('fiscal_close_account_invalid');
      }
      final closing = number(row['closing_debit_minus_credit_minor']);
      if ({'revenue', 'expense'}.contains(row['type'])) {
        if (number(row['opening_debit_minus_credit_minor']) != 0) {
          throw StateError('fiscal_prior_income_requires_close');
        }
        income -= BigInt.from(closing);
        if (closing != 0) {
          lines.add({
            'account': code,
            'debit': closing < 0 ? -closing : 0,
            'credit': closing > 0 ? closing : 0,
          });
        }
      } else if ({'asset', 'liability', 'equity'}.contains(row['type'])) {
        balances[code] = closing;
      } else {
        throw StateError('fiscal_close_account_invalid');
      }
    }
    if (income.abs() > BigInt.from(9007199254740991) ||
        income != BigInt.from(number(review['period_net_income_minor']))) {
      throw StateError('fiscal_close_income_mismatch');
    }
    final net = income.toInt();
    if (net != 0) {
      lines.add({
        'account': retained,
        'debit': net < 0 ? -net : 0,
        'credit': net > 0 ? net : 0,
      });
    }
    final carry = BigInt.from(balances[retained] ?? 0) - income;
    if (carry.abs() > BigInt.from(9007199254740991)) {
      throw StateError('fiscal_close_amount_invalid');
    }
    balances[retained] = carry.toInt();
    var debit = BigInt.zero, credit = BigInt.zero, total = BigInt.zero;
    for (final line in lines) {
      debit += BigInt.from(line['debit'] as int);
      credit += BigInt.from(line['credit'] as int);
    }
    for (final value in balances.values) {
      total += BigInt.from(value);
    }
    if (debit != credit ||
        total != BigInt.zero ||
        debit > BigInt.from(9007199254740991)) {
      throw StateError('fiscal_close_reconciliation_failed');
    }
    return {
      'closing_lines': lines,
      'total_debit': debit.toInt(),
      'total_credit': credit.toInt(),
      'net_income_minor': net,
      'opening_balances': [
        for (final code in balances.keys.toList()..sort())
          {'account': code, 'debit_minus_credit_minor': balances[code]},
      ],
      'opening_not_reposted_to_continuous_ledger': true,
    };
  }
}

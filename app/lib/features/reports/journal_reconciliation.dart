/// Read-only reconciliation over posted journal entries for one company and
/// one currency. It reuses the same persisted records that feed
/// LocalFinancialReports' trial-balance path — no second data source, no
/// posting, no totals math beyond debit/credit summation.
class JournalLedgerReconcile {
  const JournalLedgerReconcile(this.entries, this.accounts);
  final List<Map<String, dynamic>> entries;
  final Map<String, Map<String, dynamic>> accounts;

  Map<String, dynamic> reconcile({required String currency}) {
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(currency)) {
      throw StateError('reconcile_currency_invalid');
    }
    final debit = <String, int>{}, credit = <String, int>{};
    var totalDebit = 0, totalCredit = 0;
    for (final entry in entries) {
      // Only immutable (posted) entries count; drafts must never appear.
      if (entry['immutable'] != true) continue;
      if ('${entry['company_id'] ?? entry['_company'] ?? ''}'.isEmpty) continue;
      if ('${entry['currency']}' != currency) continue;
      for (final line
          in (entry['lines'] as List? ?? []).whereType<Map>()) {
        final account = '${line['account']}';
        if (!accounts.containsKey(account)) {
          throw StateError('posting_account_invalid');
        }
        final dr = (line['debit'] as num?)?.toInt() ?? 0;
        final cr = (line['credit'] as num?)?.toInt() ?? 0;
        if (dr > 0) debit[account] = (debit[account] ?? 0) + dr;
        if (cr > 0) credit[account] = (credit[account] ?? 0) + cr;
        totalDebit += dr;
        totalCredit += cr;
      }
    }
    final rows = <Map<String, dynamic>>[];
    for (final code in {...debit.keys, ...credit.keys}) {
      final dr = debit[code] ?? 0, cr = credit[code] ?? 0;
      final account = accounts[code]!;
      rows.add({
        'code': code,
        'nameAr': account['name_ar'],
        'debitMinor': dr,
        'creditMinor': cr,
        'balanceMinor': dr - cr,
      });
    }
    rows.sort((a, b) => '${a['code']}'.compareTo('${b['code']}'));
    return {
      'rows': rows,
      'currency': currency,
      'totals': {
        'debitMinor': totalDebit,
        'creditMinor': totalCredit,
        'balanced': totalDebit == totalCredit,
      },
    };
  }
}

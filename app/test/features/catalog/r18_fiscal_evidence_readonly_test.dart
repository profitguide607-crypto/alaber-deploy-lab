import 'dart:convert';
import 'dart:io';

import 'package:app/features/accounting/fiscal_balance_evidence.dart';
import 'package:app/features/accounting/local_fiscal_review.dart';
import 'package:flutter_test/flutter_test.dart';

// Reads previously accepted UI report evidence. No local database is opened,
// no journal entry is constructed, and no transactions are generated.
List<Map<String, dynamic>> retainedBalances() {
  final data = jsonDecode(
    File('../docs/quality-round17-closure-progress/reconciliation.json')
        .readAsStringSync(),
  ) as Map;
  final accounts = data['accounts'] as Map;
  return [
    for (final entry in accounts.entries)
      {
        'account': entry.key,
        'type': switch ('${entry.key}'[0]) {
          '1' => 'asset',
          '2' => 'liability',
          '3' => 'equity',
          '4' => 'revenue',
          _ => 'expense',
        },
        'opening_debit_minus_credit_minor': 0,
        'movement_debit_minus_credit_minor':
            (entry.value['debitMinor'] as int) -
            (entry.value['creditMinor'] as int),
        'closing_debit_minus_credit_minor':
            (entry.value['debitMinor'] as int) -
            (entry.value['creditMinor'] as int),
      },
  ];
}

void main() {
  test('retained real UI report reconciles without business writes', () {
    final result = FiscalBalanceEvidence.reconcile(retainedBalances());
    expect(result['all_arithmetic_balanced'], true);
    expect(result['period_income_minor'], -83);
    expect(result['assets_minor'], 917);
    expect(result['posted_equity_minor'], 1000);
    expect(result['annual_close_verified'], false);
    expect(result['opening_document_verified'], false);
  });
  test('carried P&L balances are not accepted as an opening document', () {
    final rows = retainedBalances()
        .map(
          (r) => {
            ...r,
            'opening_debit_minus_credit_minor':
                r['closing_debit_minus_credit_minor'],
            'movement_debit_minus_credit_minor': 0,
          },
        )
        .toList();
    final result = FiscalBalanceEvidence.reconcile(rows);
    expect(
      result['prior_income_accounts_requiring_close_evidence'],
      contains('5320'),
    );
    expect(result['period_income_minor'], 0);
    expect(result['unclosed_cumulative_income_minor'], -83);
    expect(result['opening_document_verified'], false);
  });
  test('broken balance continuity is rejected, not plugged', () {
    final rows = retainedBalances();
    rows.first['closing_debit_minus_credit_minor'] = 999;
    expect(() => FiscalBalanceEvidence.reconcile(rows), throwsStateError);
  });
  test('duplicate accounts are rejected', () {
    final rows = retainedBalances();
    rows.add({...rows.first});
    expect(() => FiscalBalanceEvidence.reconcile(rows), throwsStateError);
  });
  test('fractional source balances are rejected', () {
    final rows = retainedBalances();
    rows.first['opening_debit_minus_credit_minor'] = 1.5;
    expect(() => FiscalBalanceEvidence.reconcile(rows), throwsStateError);
  });
  test(
    'configured fiscal boundary handles leap-day anchor without clock changes',
    () {
      expect(LocalFiscalReview.range('2024-02-29', 2025), [
        '2025-02-28',
        '2026-02-27',
        '2026-02-28',
      ]);
      expect(LocalFiscalReview.range('2024-02-29', 2027), [
        '2027-02-28',
        '2028-02-28',
        '2028-02-29',
      ]);
      expect(() => LocalFiscalReview.date('2026-02-30'), throwsStateError);
    },
  );
}

import 'package:app/features/accounting/fiscal_close_plan.dart';
import 'package:flutter_test/flutter_test.dart';

// Arithmetic evidence only. Does not invoke close(), a database or a journal.
void main() {
  Map<String, dynamic> review({
    int income = 70,
    List<String> blockers = const [],
  }) => {
    'source_journal_count': 2,
    'blockers': ['annual_close_open_rollforward_not_UI_accepted', ...blockers],
    'period_net_income_minor': income,
    'balances': [
      {
        'account': 'CASH',
        'type': 'asset',
        'opening_debit_minus_credit_minor': 0,
        'closing_debit_minus_credit_minor': 70,
      },
      {
        'account': 'REVENUE',
        'type': 'revenue',
        'opening_debit_minus_credit_minor': 0,
        'closing_debit_minus_credit_minor': -100,
      },
      {
        'account': 'EXPENSE',
        'type': 'expense',
        'opening_debit_minus_credit_minor': 0,
        'closing_debit_minus_credit_minor': 30,
      },
    ],
  };
  test(
    'closing zeros income accounts and carries profit to retained earnings',
    () {
      final plan = FiscalClosePlan.build(review(), 'RETAINED');
      expect(plan['total_debit'], 100);
      expect(plan['total_credit'], 100);
      expect(plan['net_income_minor'], 70);
      expect(plan['opening_balances'], [
        {'account': 'CASH', 'debit_minus_credit_minor': 70},
        {'account': 'RETAINED', 'debit_minus_credit_minor': -70},
      ]);
      expect(plan['opening_not_reposted_to_continuous_ledger'], true);
    },
  );
  test('unended year or missing FX transition cannot be bypassed', () {
    expect(
      () => FiscalClosePlan.build(
        review(blockers: ['fiscal_year_not_ended']),
        'RETAINED',
      ),
      throwsStateError,
    );
    expect(
      () => FiscalClosePlan.build(
        review(blockers: ['cash_unrealized_rollforward_evidence_required']),
        'RETAINED',
      ),
      throwsStateError,
    );
  });
  test('loss is carried as a debit without fabricating profit', () {
    final r = review(income: -70);
    r['balances'] = [
      {
        'account': 'CASH',
        'type': 'asset',
        'opening_debit_minus_credit_minor': 0,
        'closing_debit_minus_credit_minor': -70,
      },
      {
        'account': 'EXPENSE',
        'type': 'expense',
        'opening_debit_minus_credit_minor': 0,
        'closing_debit_minus_credit_minor': 70,
      },
    ];
    final plan = FiscalClosePlan.build(r, 'RETAINED');
    expect(plan['total_debit'], 70);
    expect(plan['total_credit'], 70);
    expect(
      (plan['opening_balances'] as List).last['debit_minus_credit_minor'],
      70,
    );
  });
  test('unreconciled ledger cannot become an opening document', () {
    final r = review();
    (r['balances'] as List).first['closing_debit_minus_credit_minor'] = 71;
    expect(() => FiscalClosePlan.build(r, 'RETAINED'), throwsStateError);
  });
  test('empty history and wrong income total are not closeable', () {
    expect(
      () => FiscalClosePlan.build({
        ...review(),
        'source_journal_count': 0,
      }, 'RETAINED'),
      throwsStateError,
    );
    expect(
      () => FiscalClosePlan.build(review(income: 71), 'RETAINED'),
      throwsStateError,
    );
  });
}

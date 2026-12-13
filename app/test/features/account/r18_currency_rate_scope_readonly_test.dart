import 'dart:convert';

import 'package:app/features/account/currency_rate_scope.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const valid = <String, dynamic>{
    '_company': 'company-a',
    'company_id': 'company-a',
    'base_currency': 'YER',
    'currency': 'USD',
    'numerator': 10,
    'denominator': 1,
  };
  bool matches(Map<String, dynamic> row, {String base = 'YER'}) =>
      CurrencyRateScope.matches(
        row,
        company: 'company-a',
        functionalCurrency: base,
      );

  test('an explicitly scoped rate remains available for its original base', () {
    expect(matches(valid), isTrue);
  });
  test('changing functional currency cannot relabel a historical rate', () {
    expect(matches(valid, base: 'SAR'), isFalse);
  });
  test('legacy row without a base is excluded rather than guessed', () {
    expect(matches({...valid}..remove('base_currency')), isFalse);
  });
  test('contradictory base aliases fail closed', () {
    expect(matches({...valid, 'baseCurrency': 'EUR'}), isFalse);
  });
  test('contradictory company aliases fail closed', () {
    expect(matches({...valid, 'companyId': 'company-b'}), isFalse);
  });
  test('all supported explicit base and company aliases agree', () {
    expect(
      matches({'companyId': 'company-a', 'functionalCurrency': 'YER'}),
      isTrue,
    );
  });
  test('missing company or functional currency cannot establish scope', () {
    expect(matches({'base_currency': 'YER'}), isFalse);
    expect(
      CurrencyRateScope.matches(
        valid,
        company: 'company-a',
        functionalCurrency: null,
      ),
      isFalse,
    );
  });
  test(
    'read validation cannot modify amount, identity, approval or history',
    () {
      final row = Map<String, dynamic>.from(valid);
      final before = jsonEncode(row);
      matches(row, base: 'SAR');
      expect(jsonEncode(row), before);
    },
  );
}

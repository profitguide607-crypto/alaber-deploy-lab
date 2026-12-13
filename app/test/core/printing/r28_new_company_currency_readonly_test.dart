import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/core/local_offline/neutral_company_currency.dart';

void main() {
  Map<String, dynamic>? plan(
    String code, {
    Map<String, dynamic>? old,
    bool deleted = false,
    bool pending = false,
  }) => newCompanyCurrencyDefinition(
    code: code,
    existing: old,
    deleted: deleted,
    pending: pending,
  );
  test(
    'explicit USD new company registers precision 2 without exchange rate',
    () {
      final row = plan('USD')!;
      expect(row['minor_unit'], 2);
      expect(row.containsKey('rate'), isFalse);
      expect(row.containsKey('balance'), isFalse);
    },
  );
  test('explicit YER keeps natural integer denomination', () {
    expect(plan('YER')!['minor_unit'], 0);
  });
  test('registered custom precision remains untouched', () {
    expect(plan('USD', old: {'code': 'USD', 'minor_unit': 4}), isNull);
  });
  test('unknown currency needs explicit prior registration', () {
    expect(() => plan('JPY'), throwsStateError);
    expect(plan('JPY', old: {'code': 'JPY', 'minor_unit': 0}), isNull);
  });
  test('invalid existing precision is not overwritten', () {
    for (final value in [-1, 5, '2', null]) {
      expect(
        () => plan('USD', old: {'code': 'USD', 'minor_unit': value}),
        throwsStateError,
      );
    }
  });
  test('disabled deleted pending currencies fail closed', () {
    expect(
      () => plan(
        'USD',
        old: {'code': 'USD', 'minor_unit': 2, 'is_active': false},
      ),
      throwsStateError,
    );
    expect(() => plan('USD', deleted: true), throwsStateError);
    expect(() => plan('USD', pending: true), throwsStateError);
  });
  test('malformed code cannot become registry metadata', () {
    for (final code in ['', 'usd', 'USD ', '*', '../']) {
      expect(() => plan(code), throwsStateError);
    }
  });
  test(
    'company setup registers metadata before chart only on explicit creation',
    () {
      final source = File(
        'lib/core/local_offline/neutral_company_defaults.dart',
      ).readAsStringSync();
      expect(
        source.indexOf('registerNewCompanyCurrency'),
        lessThan(source.indexOf('seedDefaultChart(store')),
      );
      expect(source, contains('functionalCurrency: currency'));
      final repo = File('lib/features/account/company_admin_repository.dart')
          .readAsStringSync();
      expect(repo, contains('return database.transaction(()'));
      expect(
        repo,
        contains(
          "seedNeutralCompanyDefaults(store, id, normalized['currency']!)",
        ),
      );
    },
  );
  test(
    'existing chart is not converted or reseeded in currency override branch',
    () {
      final source = File(
        'lib/features/accounting/default_chart_of_accounts.dart',
      ).readAsStringSync();
      expect(source, contains('if (existing == null)'));
      expect(source, contains("'currency': functionalCurrency"));
      expect(source, contains("'currencies': functionalCurrency"));
      expect(source, isNot(contains('deleteEntity')));
    },
  );
  test('explicit currency save keeps history lock and registers metadata', () {
    final source = File('lib/features/account/currency_settings_guard.dart')
        .readAsStringSync();
    expect(
      source.indexOf("throw StateError('functional_currency_history_locked')"),
      lessThan(
        source.indexOf('_ensureLocalCurrencyMetadata(local, currency, actor)'),
      ),
    );
  });
}

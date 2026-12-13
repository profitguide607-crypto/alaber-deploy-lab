import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/account/currency_settings_models.dart';

void main() {
  final at = DateTime.utc(2026, 10, 31, 12);
  const precisions = {'YER': 0, 'USD': 2, 'JOD': 3};
  ExchangeRate rate(
    String code,
    int numerator, {
    int denominator = 1,
    int days = -1,
    bool pending = false,
    String company = 'a',
  }) => ExchangeRate(
    companyId: company,
    currency: code,
    rate: CurrencyRateValue(numerator: numerator, denominator: denominator),
    validFrom: at.add(Duration(days: days)),
    pending: pending,
  );
  CurrencySettingsSnapshot snapshot(List<ExchangeRate> rates) =>
      CurrencySettingsSnapshot(
        companyId: 'a',
        functionalCurrency: 'YER',
        rates: rates,
        fromLocal: true,
      );
  Map<String, dynamic> quote(
    CurrencySettingsSnapshot s,
    String from,
    String to,
    int amount,
  ) => s.quotePayment(
    from: from,
    to: to,
    amountMinor: amount,
    precisions: precisions,
    asOf: at,
  );
  test(
    'same currency always multiplies by one and never implies settlement',
    () {
      final q = quote(snapshot([]), 'USD', 'USD', 1250);
      expect(q['to_amount_minor'], 1250);
      expect(q['numerator'], 1);
      expect(q['denominator'], 1);
      expect(q['settled'], false);
    },
  );
  test('registered precision is included in FX factor without floating-point drift', () {
    final s = snapshot([rate('USD', 250)]);
    final q = quote(s, 'USD', 'YER', 10000);
    expect(q['to_amount_minor'], 25000);
    expect(q['numerator'], 5);
    expect(q['denominator'], 2);
    expect(quote(s, 'YER', 'USD', 25000)['to_amount_minor'], 10000);
    expect((q['source_rate'] as Map)['currency'], 'USD');
  });
  test('cross rate with three-digit currency is rounded half-up in target minor units', () {
    final s = snapshot([rate('USD', 250), rate('JOD', 350)]);
    expect(quote(s, 'USD', 'JOD', 10000)['to_amount_minor'], 71429);
    expect(
      quote(
        snapshot([rate('USD', 1, denominator: 2)]),
        'USD',
        'YER',
        100,
      )['to_amount_minor'],
      1,
    );
  });
  test('future pending and other-company rates cannot override approved historical rates', () {
    final s = snapshot([
      rate('USD', 250),
      rate('USD', 999, days: 1),
      rate('USD', 888, days: 0, pending: true),
      rate('USD', 777, days: 0, company: 'b'),
    ]);
    expect(quote(s, 'USD', 'YER', 10000)['to_amount_minor'], 25000);
  });
  test('missing approved rates or currency precision fail closed', () {
    for (final s in [
      snapshot([]),
      snapshot([rate('USD', 250, pending: true)]),
    ]) {
      expect(() => quote(s, 'USD', 'YER', 10000), throwsStateError);
    }
    expect(
      () => snapshot([]).quotePayment(
        from: 'XYZ',
        to: 'XYZ',
        amountMinor: 1,
        precisions: precisions,
        asOf: at,
      ),
      throwsStateError,
    );
  });
  test('negative amounts and overflowing conversions are rejected', () {
    final s = snapshot([rate('USD', 250)]);
    expect(() => quote(s, 'USD', 'YER', -1), throwsStateError);
    expect(
      () => quote(s, 'USD', 'YER', maxSafeCurrencyInteger),
      throwsStateError,
    );
  });
}

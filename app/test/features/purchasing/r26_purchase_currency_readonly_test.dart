import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/catalog/catalog_models.dart';
import 'package:app/features/purchasing/purchase_currency_selection.dart';

void main() {
  const units = [
    CurrencyUnit('EUR', 2),
    CurrencyUnit('YER', 0),
    CurrencyUnit('USD', 2),
  ];
  CurrencyUnit? resolve({
    String? selected,
    Map<String, dynamic>? company = const {'currency': 'YER'},
    List<CurrencyUnit> registered = units,
    bool allowCompanyDefault = true,
  }) => resolvePurchaseCurrency(
    selected: selected,
    company: company,
    registered: registered,
    allowCompanyDefault: allowCompanyDefault,
  );

  test('new invoice uses company currency, not first registry entry', () {
    final unit = resolve();
    expect(unit?.code, 'YER');
    expect(unit?.minorUnit, 0);
  });
  test('functional currency takes precedence', () {
    expect(
      resolve(company: {'currency': 'YER', 'functional_currency': 'USD'})?.code,
      'USD',
    );
  });
  test('explicit registered selection survives a rebuild', () {
    expect(resolve(selected: 'EUR')?.code, 'EUR');
  });
  test('changing company changes only a new draft default', () {
    expect(resolve(company: {'currency': 'USD'})?.code, 'USD');
    expect(resolve(company: {'currency': 'YER'})?.code, 'YER');
  });
  test(
    'unknown selected code does not silently replace financial precision',
    () {
      expect(resolve(selected: 'SAR'), isNull);
    },
  );
  test('missing company does not invent a currency', () {
    expect(resolve(company: null), isNull);
  });
  test('unregistered company currency does not use EUR', () {
    expect(resolve(company: {'currency': 'SAR'}), isNull);
    expect(resolve(registered: []), isNull);
  });
  test('invalid functional code does not downgrade to another code', () {
    expect(
      resolve(company: {'functional_currency': 'bad', 'currency': 'YER'}),
      isNull,
    );
  });
  test(
    'return waits for original invoice currency rather than company default',
    () {
      expect(resolve(allowCompanyDefault: false), isNull);
      expect(resolve(selected: 'USD', allowCompanyDefault: false)?.code, 'USD');
    },
  );
  test('invalid precision is rejected', () {
    expect(resolve(registered: [const CurrencyUnit('YER', -1)]), isNull);
    expect(resolve(registered: [const CurrencyUnit('YER', 5)]), isNull);
  });
  test(
    'screen connects same selected code to totals and keeps reset fence',
    () {
      final source = File(
        'lib/features/purchasing/purchase_invoice_screen.dart',
      ).readAsStringSync();
      final lifecycle = File(
        'lib/features/purchasing/purchase_invoice_lifecycle.dart',
      ).readAsStringSync();
      expect(source, contains('allowCompanyDefault: !isReturn'));
      expect(source, contains('_currency ??= active.code'));
      expect(source, isNot(contains('currencies.first,')));
      expect(source, contains('if (hadScope) _resetInvoiceDraft()'));
      expect(lifecycle, contains('_currency = null'));
      expect(
        lifecycle,
        contains("_currency = invoice['currency']?.toString()"),
      );
    },
  );
}

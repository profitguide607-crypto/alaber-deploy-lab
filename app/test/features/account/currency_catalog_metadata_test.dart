import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/account/currency_catalog_repository.dart';

void main() {
  test('explicit currency metadata supports three or two decimals without monetary defaults', () {
    final jod = validateCurrencyDefinition(
      code: 'jod',
      nameAr: 'دينار أردني',
      nameEn: 'Jordanian Dinar',
      minorUnit: 3,
    );
    final egp = validateCurrencyDefinition(
      code: ' EGP ',
      nameAr: 'جنيه مصري',
      nameEn: 'Egyptian Pound',
      minorUnit: 2,
    );
    expect(jod.code, 'JOD');
    expect(jod.minorUnit, 3);
    expect(egp.code, 'EGP');
    expect(egp.minorUnit, 2);
  });
  test('invalid metadata and control characters are rejected', () {
    for (final code in ['', '../', 'US', 'USDD', '<x>']) {
      expect(
        () => validateCurrencyDefinition(
          code: code,
          nameAr: 'عملة',
          nameEn: 'Currency',
          minorUnit: 2,
        ),
        throwsFormatException,
      );
    }
    for (final digits in [-1, 5]) {
      expect(
        () => validateCurrencyDefinition(
          code: 'EGP',
          nameAr: 'عملة',
          nameEn: 'Currency',
          minorUnit: digits,
        ),
        throwsFormatException,
      );
    }
    expect(
      () => validateCurrencyDefinition(
        code: 'EGP',
        nameAr: 'عملة\n',
        nameEn: 'Cur\u0000rency',
        minorUnit: 2,
      ),
      throwsFormatException,
    );
  });
  test('registered metadata overrides display defaults without rewriting precision', () {
    final units = catalogDefinitions([
      {
        'code': 'USD',
        'name_ar': 'اسم معتمد',
        'name_en': 'Existing label',
        'minor_unit': 4,
      },
      {
        'code': 'JOD',
        'name_ar': 'دينار أردني',
        'name_en': 'Jordanian Dinar',
        'minor_unit': 3,
      },
    ]);
    expect(units.singleWhere((u) => u.code == 'USD').minorUnit, 4);
    expect(units.singleWhere((u) => u.code == 'JOD').minorUnit, 3);
  });
  test(
    'disabled or malformed existing definitions never reappear via fallback',
    () {
      final units = catalogDefinitions([
        {
          'code': 'USD',
          'name_ar': 'دولار',
          'name_en': 'Dollar',
          'minor_unit': 2,
          'is_active': 0,
        },
        {
          'code': 'EUR',
          'name_ar': 'يورو',
          'name_en': 'Euro',
          'minor_unit': '2',
        },
      ]);
      expect(units.any((u) => u.code == 'USD' || u.code == 'EUR'), isFalse);
    },
  );
}

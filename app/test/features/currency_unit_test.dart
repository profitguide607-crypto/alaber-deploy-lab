import 'package:app/features/catalog/catalog_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formats amounts using the server-provided minor unit', () {
    expect(const CurrencyUnit('JOD', 3).format(18500), '18.500 JOD');
    expect(const CurrencyUnit('JPY', 0).format(125000), '125,000 JPY');
    expect(const CurrencyUnit('KWD', 3).format(-1250), '-1.250 KWD');
    expect(const CurrencyUnit('USD', 2).format(123456), '1,234.56 USD');
  });
}

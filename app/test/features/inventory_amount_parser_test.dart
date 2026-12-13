import 'package:app/features/catalog/inventory_amount_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('converts exact decimal amounts using the server minor unit', () {
    expect(parseInventoryMinorAmount('12.345', 3), 12345);
    expect(parseInventoryMinorAmount('12.5', 2), 1250);
    expect(parseInventoryMinorAmount('12', 0), 12);
  });

  test('rejects invalid precision, signs and unsafe cost limits', () {
    expect(parseInventoryMinorAmount('1.2345', 3), isNull);
    expect(parseInventoryMinorAmount('-1.00', 2), isNull);
    expect(parseInventoryMinorAmount('1000000000001', 0), isNull);
  });
}

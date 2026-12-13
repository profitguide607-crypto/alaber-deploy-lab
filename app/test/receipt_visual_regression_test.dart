import 'dart:io';
import 'dart:typed_data';

import 'package:app/features/orders/local_order_receipt.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Map<String, dynamic> order(String currency, int amount) => {
    'id': 'VISUAL-3500',
    'order_number': 'ORD-3500',
    'status': 'pending_approval',
    'currency': currency,
    'total_minor': amount,
    'delivery_fee_minor': 500,
    'created_at': '2026-10-31T14:36:00Z',
    'company': {'name_ar': 'العابر للاستيراد', 'address': 'صنعاء'},
    'items': [
      {
        'name_snapshot': 'منتج للعناية بالشعر',
        'quantity': 2,
        'unit_price_minor': 1500,
        'line_total_minor': 3000,
      },
    ],
  };
  test('currency-aware totals never scale YER down by one thousand', () {
    expect(
      LocalOrderReceiptDocument.fromOrder(order('YER', 3500)).plainText,
      contains('3,500 YER'),
    );
    expect(
      LocalOrderReceiptDocument.fromOrder(order('JOD', 1250)).plainText,
      contains('1.250 JOD'),
    );
    expect(
      LocalOrderReceiptDocument.fromOrder(order('USD', 3500)).plainText,
      contains('35.00 USD'),
    );
  });
  test(
    'export actual revised Arabic receipt for rendered visual inspection',
    () async {
      final font = ByteData.sublistView(
        File('assets/fonts/NotoSansArabic-Regular.ttf').readAsBytesSync(),
      );
      final bytes = await LocalOrderReceiptDocument.fromOrder(
        order('YER', 3500),
      ).toPdf(fontData: font);
      expect(bytes.length, greaterThan(10000));
      final output = Platform.environment['RECEIPT_AUDIT_PDF'];
      if (output != null) {
        File(output).writeAsBytesSync(bytes);
      }
    },
  );
}

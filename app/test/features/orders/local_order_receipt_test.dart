import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:app/features/orders/local_order_receipt.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final pendingOrder = <String, dynamic>{
    'id': 'local-order-1',
    'order_number': 'local-order-1',
    'status': 'pending_sync',
    'local_pending': true,
    'currency': 'JOD',
    'total_minor': 1250,
    'created_at': '2026-10-21T12:00:00Z',
    'items': [
      {'name_snapshot': 'قلم عربي', 'quantity': 2, 'line_total_minor': 1250},
    ],
  };

  test('pending local order is never an official invoice', () {
    final document = LocalOrderReceiptDocument.fromOrder(pendingOrder);

    expect(document.isPending, isTrue);
    expect(document.isOfficialInvoice, isFalse);
    expect(document.officialStatusNotice, contains('ليس فاتورة رسمية'));
    expect(document.officialStatusNotice, contains('لا يثبت الدفع'));
    expect(document.plainText, contains('إيصال طلب محلي'));
    expect(document.plainText, contains('قلم عربي'));
  });

  test('missing order id is rejected before any file is created', () {
    expect(
      () => LocalOrderReceiptDocument.fromOrder({'status': 'pending_sync'}),
      throwsFormatException,
    );
  });

  test('local receipt renders a PDF with an embedded Arabic font', () async {
    final fontBytes = File('assets/fonts/NotoSansArabic-Regular.ttf')
        .readAsBytesSync();
    final fontData = ByteData.sublistView(Uint8List.fromList(fontBytes));
    final bytes = await LocalOrderReceiptDocument.fromOrder(pendingOrder)
        .toPdf(fontData: fontData);

    expect(utf8.decode(bytes.take(5).toList()), '%PDF-');
    expect(bytes, contains(0x25)); // PDF header contains '%' and is non-empty.
    expect(bytes.length, greaterThan(10 * 1024));
  });
}

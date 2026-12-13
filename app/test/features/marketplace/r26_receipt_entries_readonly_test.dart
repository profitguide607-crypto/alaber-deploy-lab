import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final path in [
    'lib/features/orders/orders_screen.dart',
    'lib/features/orders/order_desk_screens.dart',
  ]) {
    test(
      '$path routes receipt-policy delivery through local consent screen',
      () {
        final s = File(path).readAsStringSync();
        expect(s, contains("status == 'delivered' &&"));
        expect(s, contains("['recognition_policy'] == 'on_receipt_v1'"));
        expect(s, contains('CustomerReceiptScreen(orderId:'));
        final start = s.indexOf("status == 'delivered' &&");
        final routeEnd = s.indexOf('return;', start);
        final remoteOrTransition = s.indexOf(
          path.contains('orders_screen')
              ? '.changeOrderStatus('
              : '.transition(',
          start,
        );
        expect(routeEnd, greaterThan(start));
        expect(remoteOrTransition, greaterThan(routeEnd));
      },
    );
  }
  test('local carrier editor favors company functional currency', () {
    final s = File('lib/features/shipping/local_partner_editor.dart')
        .readAsStringSync();
    expect(s, contains("['functional_currency']"));
    expect(s, contains('currencies.firstOrNull'));
  });
}

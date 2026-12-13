// R91 / LEGACY-R23-PRODUCT-COPY — source contract for the copy-cleanup round.
// Guards: protected paths untouched in spirit (no edits here), no helper text
// left below purchasing/warehouse fields, no instructional prose returning on
// the Category-A screens cleaned this round, error strings preserved.
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

String read(String p) => File(p).readAsStringSync();

void main() {
  test('purchasing fields teach through in-field placeholders only', () {
    for (final p in [
      'lib/features/purchasing/purchase_invoice_fields.dart',
      'lib/features/purchasing/purchase_monetary_panel.dart',
    ]) {
      final src = read(p);
      expect(src.contains("helperText: '"), isFalse, reason: '$p still has instructional helperText');
      expect(src.contains('hintText:'), isTrue, reason: '$p must carry in-field hints');
    }
  });

  test('category-A empty states are one sentence, no coaching', () {
    final desk = read('lib/features/orders/order_desk_screens.dart');
    expect(desk.contains('يمكنك عرض الأرشيف'), isFalse);
    expect(desk.contains('لا توجد طلبات بانتظار الموافقة.'), isTrue);
    final track = read('lib/features/orders/order_tracking_screen.dart');
    expect(track.contains('يمكنك التواصل مع خدمة العملاء'), isFalse);
  });

  test('headers are three words or fewer', () {
    final search = read('lib/features/search/search_screen.dart');
    expect(search.contains("Text('البحث الشامل')"), isTrue);
    expect(search.contains('— محلي'), isFalse);
  });

  test('financial and legal warnings survive the cleanup', () {
    final orders = read('lib/features/orders/orders_screen.dart');
    expect(orders.contains('ليس فاتورة رسمية'), isTrue);
    final cart = read('lib/features/cart/cart_checkout_review.dart');
    expect(cart.contains('يتطلب سعر صرف معتمدًا'), isTrue);
  });

  test('error strings are preserved verbatim', () {
    final inv = read('lib/features/purchasing/purchase_invoice_fields.dart');
    expect(inv.contains("'سعر صرف غير صالح'"), isTrue);
    expect(inv.contains("'النسبة غير صحيحة.'"), isTrue);
    expect(inv.contains("'النسبة بين 0 و100.'"), isTrue);
  });
}

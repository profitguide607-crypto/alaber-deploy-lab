import 'package:flutter_test/flutter_test.dart';
import 'package:app/core/authorization/store_scope_guard.dart';
import 'package:app/features/store_engine/catalog_gallery.dart';
import 'package:app/features/store_engine/store_view_engine.dart';

void main() {
  test('العميل لا يفتح أي شاشة إدارة', () {
    for (final String path in <String>[
      '/admin/catalog',
      '/store-reports',
      '/admin/users',
      '/permissions',
      '/bank-accounts',
      '/wallet-accounts',
      '/chart-of-accounts',
      '/inventory',
    ]) {
      final bool ok = canOpenPath(ViewerRole.customer, path);
      // ignore: avoid_print
      print('CUSTOMER $path → $ok');
      expect(ok, isFalse, reason: 'العميل محجوب عن $path');
    }
  });

  test('العميل يفتح المتجر والسلة والطلبات والحساب فقط', () {
    for (final String path in <String>['/catalog', '/categories', '/products', '/cart', '/orders', '/account']) {
      expect(canOpenPath(ViewerRole.customer, path), isTrue, reason: path);
    }
  });

  test('الإدارة تفتح كل المسارات', () {
    expect(canOpenPath(ViewerRole.admin, '/store-reports'), isTrue);
    expect(canOpenPath(ViewerRole.staff, '/inventory'), isTrue);
  });

  test('الزائر لا يصل لبيانات الإدارة أيضاً', () {
    expect(canOpenPath(ViewerRole.guest, '/store-reports'), isFalse);
    expect(canOpenPath(ViewerRole.guest, '/cart'), isTrue);
  });

  test('حجب حقول التكلفة والهامش عن العميل', () {
    final row = <String, dynamic>{
      'name': 'كوكيتل الشعر', 'price': 15000, 'cost_price': 9000, 'margin_bp': 4000,
    };
    final safe = stripAdminFields(row);
    // ignore: avoid_print
    print('STRIPPED=$safe');
    expect(safe.containsKey('cost_price'), isFalse);
    expect(safe.containsKey('margin_bp'), isFalse);
    expect(safe['price'], 15000);
    expect(safe['name'], 'كوكيتل الشعر');
  });

  test('ألبوم الصور: تنقّل دائري وتسمية صحيحة', () {
    final g = ProductGallery(<String>['a.jpg', 'b.jpg', 'c.jpg']);
    expect(g.label, '1 / 3');
    expect(g.current, 'a.jpg');
    expect(g.next(), 'b.jpg');
    expect(g.next(), 'c.jpg');
    expect(g.next(), 'a.jpg');
    expect(g.previous(), 'c.jpg');
    expect(g.jumpTo(5), 'c.jpg');
    final empty = ProductGallery(<String>[]);
    expect(empty.next(), isNull);
    expect(empty.label, '0 / 0');
  });

  test('ترتيب المتجر: سعر تصاعدي/تنازلي وتوفّر فقط', () {
    final rows = <Map<String, dynamic>>[
      <String, dynamic>{'name': 'ب', 'price': 20000, 'available': true},
      <String, dynamic>{'name': 'أ', 'price': 5000, 'available': false},
      <String, dynamic>{'name': 'ج', 'price': 12000, 'available': true},
    ];
    const engine = StoreViewEngine();
    final asc = engine.arrange(rows, sort: 'priceAsc');
    // ignore: avoid_print
    print('ASC=${asc.map((r) => r['name']).toList()}');
    expect(asc.map((r) => r['name']).toList(), <String>['أ', 'ج', 'ب']);

    final avail = engine.arrange(rows, onlyAvailable: true);
    // ignore: avoid_print
    print('AVAILABLE_ONLY=${avail.map((r) => r['name']).toList()}');
    expect(avail.length, 2);
    expect(avail.map((r) => r['name']), isNot(contains('أ')));
  });
}

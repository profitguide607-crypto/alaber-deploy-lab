import 'package:sqlite3/sqlite3.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/store_engine/store_engine.dart';

String _seedProduct(LocalEntityStore store, String id, int quantity) {
  store.put(
    type: 'company',
    id: 'cmp-alaber',
    payload: {'id': 'cmp-alaber', 'local_only': true, 'is_active': true},
  );
  store.put(
    type: 'warehouse',
    id: 'wh-main',
    payload: {'id': 'wh-main', 'company_id': 'cmp-alaber', 'is_active': true},
  );
  store.put(
    type: 'product',
    id: id,
    payload: {
      'id': id,
      'company_id': 'cmp-alaber',
      'warehouse_id': 'wh-main',
      'name_ar': 'كوكيتل الشعر',
      'name_en': 'Hair Cocktail',
      'sku': id,
      'price_minor': 15000,
      'sale_price': 15000,
      'currency': 'YER',
      'published': true,
      'stock_qty': quantity,
    },
  );
  return id;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('المنتج يظهر في السلة: كتابة cart_line وقراءتها من نفس النطاق', () {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    final store = LocalEntityStore(db);
    final engine = StoreEngine(store);
    final productId = _seedProduct(store, 'CART-1', 10);
    const scope = 'guest:dev-1:cmp-alaber:wh-main';

    expect(engine.cartLines(scope), isEmpty);

    final row = engine.addToCart(
      scope: scope,
      productId: productId,
      companyId: 'cmp-alaber',
      warehouseId: 'wh-main',
      quantity: 2,
    );
    // ignore: avoid_print
    print(
      'CART_ROW id=${row?['variant_id']} qty=${row?['quantity']} price=${row?['unit_price']} cur=${row?['currency']} img=${row?['image_url']}',
    );
    expect(row, isNotNull);
    expect(
      row!['variant_id'],
      productId,
      reason: 'معرّف المتغيّر = معرّف المنتج',
    );
    expect(row['quantity'], 2);
    expect(row['unit_price'], 15000);

    final lines = store.listScoped('cart_line', scope);
    expect(lines.length, 1);
    expect(lines.single['quantity'], 2);
    expect(engine.cartTotal(scope), 30000);

    // نطاق آخر (شركة أخرى/جلسة أخرى) لا يرى هذا السطر — عزل السلة
    expect(
      store.listScoped('cart_line', 'guest:dev-1:cmp-novaclear:wh-main'),
      isEmpty,
    );
  });

  test('لا سلة بلا كمية في المستودع المختار', () {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    final store = LocalEntityStore(db);
    final engine = StoreEngine(store);
    final productId = _seedProduct(store, 'CART-2', 1);

    final okRow = engine.addToCart(
      scope: 's1',
      productId: productId,
      companyId: 'cmp-alaber',
      warehouseId: 'wh-main',
      quantity: 1,
    );
    expect(okRow, isNotNull);

    final tooMuch = engine.addToCart(
      scope: 's2',
      productId: productId,
      companyId: 'cmp-alaber',
      warehouseId: 'wh-main',
      quantity: 5,
    );
    // ignore: avoid_print
    print('OVER_QTY=$tooMuch');
    expect(tooMuch, isNull, reason: 'الكمية أكبر من المتاح = لا إضافة');
    expect(engine.cartLines('s2'), isEmpty);
  });
}

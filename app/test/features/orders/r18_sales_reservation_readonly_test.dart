import 'package:app/features/cart/local_checkout_product_guard.dart';
import 'package:app/features/catalog/order_stock_reservations.dart';
import 'package:flutter_test/flutter_test.dart';

// Pure in-memory evidence only: no database, repository, order creation or posting.
void main() {
  Map<String, dynamic> order(String id, String status, int quantity) => {
    'id': id,
    'company_id': 'c',
    'warehouse_id': 'w',
    'status': status,
    'items': [
      {'variantId': 'p', 'quantity': quantity},
    ],
  };
  int reserved(List<Map<String, dynamic>> rows, {String? except}) =>
      OrderStockReservations.reserved(
        orders: rows,
        company: 'c',
        warehouse: 'w',
        product: 'p',
        exceptOrder: except,
      );
  test('open order states reserve once without stock or journal writes', () {
    expect(
      reserved([
        order('1', 'pending_approval', 2),
        order('2', 'approved', 3),
        order('3', 'preparing', 1),
      ]),
      6,
    );
  });
  test(
    'shipment cancellation rejection and completed orders release reservation',
    () {
      for (final status in ['shipped', 'delivered', 'cancelled', 'rejected']) {
        expect(reserved([order('1', status, 2)]), 0);
      }
    },
  );
  test('shipping excludes its own reservation but not other orders', () {
    expect(
      reserved([
        order('1', 'preparing', 2),
        order('2', 'approved', 3),
      ], except: '1'),
      3,
    );
  });
  test('warehouse and company reservations never leak across scope', () {
    expect(
      reserved([
        {...order('1', 'approved', 2), 'company_id': 'other'},
        {...order('2', 'approved', 3), 'warehouse_id': 'other'},
      ]),
      0,
    );
  });
  test('ambiguous duplicate order and invalid quantity fail closed', () {
    expect(
      () => reserved([order('1', 'approved', 2), order('1', 'approved', 2)]),
      throwsStateError,
    );
    expect(() => reserved([order('1', 'approved', 0)]), throwsStateError);
  });
  final product = <String, dynamic>{
    'id': 'p',
    'company_id': 'c',
    'warehouse_id': 'w',
    'currency': 'YER',
    'price_minor': 100,
    'published': true,
  };
  final line = <String, dynamic>{
    'variant_id': 'p',
    'unit_price_minor': 100,
    'currency': 'YER',
    'quantity': 2,
  };
  void validate({
    Map<String, dynamic>? source,
    Map<String, dynamic>? item,
    int available = 2,
  }) => LocalCheckoutProductGuard.validate(
    line: item ?? line,
    product: source ?? product,
    company: 'c',
    warehouse: 'w',
    currency: 'YER',
    available: available,
  );
  test(
    'current authoritative price scope stock and publication allow checkout',
    () => validate(),
  );
  test('changed price or currency cannot silently reuse stale cart', () {
    expect(
      () => validate(source: {...product, 'price_minor': 101}),
      throwsStateError,
    );
    expect(
      () => validate(source: {...product, 'currency': 'USD'}),
      throwsStateError,
    );
  });
  test('unpublished disabled or foreign warehouse cannot be purchased', () {
    expect(
      () => validate(source: {...product, 'published': false}),
      throwsStateError,
    );
    expect(
      () => validate(source: {...product, 'is_active': false}),
      throwsStateError,
    );
    expect(
      () => validate(source: {...product, 'warehouse_id': 'other'}),
      throwsStateError,
    );
  });
  test(
    'reservations reduce purchase capacity without allowing overbooking',
    () {
      expect(() => validate(available: 1), throwsStateError);
      expect(() => validate(item: {...line, 'quantity': 0}), throwsStateError);
    },
  );
}

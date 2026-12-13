/// Open orders reserve physical quantities without creating a stock movement
/// or changing carrying value. Shipping consumes the existing reservation;
/// cancellation/rejection release it by changing the SAME order's status.
abstract final class OrderStockReservations {
  static const activeStates = {'pending_approval', 'approved', 'preparing'};

  static int reserved({
    required Iterable<Map<String, dynamic>> orders,
    required String company,
    required String warehouse,
    required String product,
    String? exceptOrder,
  }) {
    var total = BigInt.zero;
    final seen = <String>{};
    for (final order in orders) {
      if (order['company_id'] != company ||
          order['warehouse_id'] != warehouse ||
          !activeStates.contains(order['status'])) {
        continue;
      }
      final id = order['id'];
      if (id is! String || id.isEmpty || !seen.add(id)) {
        throw StateError('order_reservation_evidence_invalid');
      }
      if (id == exceptOrder) continue;
      final items = order['items'];
      if (items is! List || items.isEmpty) {
        throw StateError('order_reservation_evidence_invalid');
      }
      for (final item in items) {
        if (item is! Map) {
          throw StateError('order_reservation_evidence_invalid');
        }
        if ((item['variantId'] ?? item['variant_id']) != product) continue;
        final quantity = item['quantity'];
        if (quantity is! int || quantity <= 0 || quantity > 9007199254740991) {
          throw StateError('order_reservation_evidence_invalid');
        }
        total += BigInt.from(quantity);
      }
    }
    if (total > BigInt.from(9007199254740991)) {
      throw StateError('order_reservation_evidence_invalid');
    }
    return total.toInt();
  }
}

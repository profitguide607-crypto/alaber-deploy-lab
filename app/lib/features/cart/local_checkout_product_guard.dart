/// The catalog record, not a stale cart snapshot, authorizes local checkout.
/// Prices are never silently replaced: a changed price requires buyer review.
abstract final class LocalCheckoutProductGuard {
  static void validate({
    required Map<String, dynamic> line,
    required Map<String, dynamic>? product,
    required String company,
    required String warehouse,
    required String currency,
    required int available,
    bool comparePrice = true,
  }) {
    if (product == null ||
        product['company_id'] != company ||
        product['warehouse_id'] != warehouse ||
        product['id'] != (line['variant_id'] ?? line['variantId']) ||
        [false, 0].contains(product['published']) ||
        [false, 0].contains(product['is_active']) ||
        {
          'draft',
          'inactive',
          'archived',
          'deleted',
          'disabled',
        }.contains(product['status'])) {
      throw StateError('checkout_product_unavailable');
    }
    final price = product['price_minor'];
    final oldPrice = line['unit_price_minor'];
    if (product['currency'] != currency ||
        line['currency'] != currency ||
        price is! int ||
        price < 0 ||
        price > 9007199254740991 ||
        oldPrice is! int ||
        oldPrice < 0 ||
        oldPrice > 9007199254740991 ||
        (comparePrice && price != oldPrice)) {
      throw StateError('checkout_product_price_changed');
    }
    final quantity = line['quantity'];
    if (quantity is! int ||
        quantity <= 0 ||
        quantity > 100000 ||
        quantity > available) {
      throw StateError('insufficient_stock');
    }
  }
}

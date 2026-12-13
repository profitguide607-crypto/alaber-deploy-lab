int? cartSubtotalMinor(List<Map<String, dynamic>> items) {
  if (items.isEmpty) return null;
  final currency = items.first['currency']?.toString();
  if (currency == null || currency.isEmpty) return null;
  const maxSafe = 9007199254740991;
  var total = 0;
  for (final item in items) {
    if (item['currency']?.toString() != currency) return null;
    final price = (item['unit_price_minor'] as num?)?.toInt();
    final quantity = (item['quantity'] as num?)?.toInt();
    if (price == null || quantity == null || price < 0 || quantity < 1) return null;
    if (price > (maxSafe - total) ~/ quantity) return null;
    total += price * quantity;
  }
  return total;
}

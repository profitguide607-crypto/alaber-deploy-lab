import 'catalog_models.dart';

/// One variant snapshot drives BOTH the displayed price and the cart payload.
/// Presentation checks do not reserve stock or replace checkout validation.
class ProductPurchaseSelection {
  ProductPurchaseSelection({
    required this.product,
    required this.variant,
    required this.units,
    this.maxQuantity = 100,
  });
  final Map<String, dynamic> product;
  final Map<String, dynamic>? variant;
  final List<CurrencyUnit> units;
  final int maxQuantity;

  Map<String, dynamic> get source => variant ?? product;
  String get id => '${source['id'] ?? ''}';
  String get currency => '${source['currency'] ?? ''}';
  CurrencyUnit? get unit => units
      .where((u) => u.code == currency && u.minorUnit >= 0 && u.minorUnit <= 4)
      .firstOrNull;
  int? get priceMinor {
    final value = source['price_minor'];
    return value is int && value >= 0 && value <= 9007199254740991
        ? value
        : null;
  }

  bool get cached => product['_cached'] == true;
  bool get active =>
      ![false, 0].contains(product['is_active']) &&
      ![
        'inactive',
        'archived',
        'deleted',
        'draft',
      ].contains(product['status']) &&
      ![false, 0].contains(source['is_active']);
  bool get availabilityKnown =>
      !cached &&
      ![false, 0].contains(source['availability_known']) &&
      ![false, 0].contains(product['availability_known']) &&
      [true, false, 0, 1].contains(source['in_stock']);
  bool get inStock =>
      availabilityKnown &&
      (source['in_stock'] == true || source['in_stock'] == 1);
  int? get available {
    final value = source['available_quantity'] ?? source['available'];
    return value is int && value >= 0 ? value : null;
  }

  bool quantityAllowed(int quantity) =>
      quantity > 0 &&
      quantity <= maxQuantity &&
      quantity <= 9007199254740991 &&
      (available == null || quantity <= available!);
  bool canAdd(int quantity) =>
      id.isNotEmpty &&
      active &&
      !cached &&
      inStock &&
      priceMinor != null &&
      unit != null &&
      quantityAllowed(quantity) &&
      BigInt.from(priceMinor!) * BigInt.from(quantity) <=
          BigInt.from(9007199254740991);
  String? get blockedReason {
    if (cached) return 'cached_description';
    if (!active) return 'inactive';
    if (priceMinor == null || unit == null) return 'price_unavailable';
    if (!availabilityKnown) return 'stock_unknown';
    if (!inStock || available == 0) return 'out_of_stock';
    return null;
  }

  String get formattedPrice =>
      priceMinor == null || unit == null ? '—' : unit!.format(priceMinor!);
}

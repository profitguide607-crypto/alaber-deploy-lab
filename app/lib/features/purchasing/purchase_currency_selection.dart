import '../catalog/catalog_models.dart';

/// Resolves display precision and the picker from the same registered code.
/// Never chooses the first registry entry or invents a monetary fallback.
CurrencyUnit? resolvePurchaseCurrency({
  required String? selected,
  required Map<String, dynamic>? company,
  required List<CurrencyUnit> registered,
  bool allowCompanyDefault = true,
}) {
  final code =
      selected ??
      (allowCompanyDefault
          ? (company?['functional_currency'] ?? company?['currency'])
                ?.toString()
          : null);
  if (code == null || !RegExp(r'^[A-Z]{3}$').hasMatch(code)) return null;
  for (final unit in registered) {
    if (unit.code == code && unit.minorUnit >= 0 && unit.minorUnit <= 4) {
      return unit;
    }
  }
  return null;
}

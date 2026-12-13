/// Structured administrator-owned service zones, never inferred from free text
/// or distance. Old categories retain their explicitly unrestricted contract;
/// new restricted categories must publish at least one named zone.
abstract final class DeliveryServiceArea {
  static List<String> validate(String policy, Iterable<String> values) {
    if (!{'all', 'listed'}.contains(policy)) {
      throw StateError('delivery_service_area_policy_invalid');
    }
    final result = <String>[];
    final seen = <String>{};
    for (final raw in values) {
      final value = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (value.isEmpty) continue;
      if (value.length > 80 ||
          RegExp(r'[\x00-\x1f\x7f]').hasMatch(value) ||
          !seen.add(value.toLowerCase())) {
        throw StateError('delivery_service_area_invalid');
      }
      result.add(value);
    }
    if (result.length > 100 ||
        (policy == 'listed' && result.isEmpty) ||
        (policy == 'all' && result.isNotEmpty)) {
      throw StateError('delivery_service_area_invalid');
    }
    return List.unmodifiable(result);
  }

  static void requireCompatible({
    required bool active,
    required String currency,
    required String orderCurrency,
    required String policy,
    required Iterable<String> areas,
    required String? selected,
    required String address,
  }) {
    final approved = validate(policy, areas);
    if (!active ||
        currency != orderCurrency ||
        address.trim().length < 5 ||
        (policy == 'listed' && !approved.contains(selected)) ||
        (policy == 'all' && selected != null && selected.isNotEmpty)) {
      throw StateError('delivery_service_area_mismatch');
    }
  }
}

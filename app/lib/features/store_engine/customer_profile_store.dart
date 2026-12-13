import '../../core/database/local_entity_store.dart';

/// حساب العميل داخل المتجر: التفضيلات، المفضلة، وإعادة الطلب من طلب سابق.
/// كل شيء في القاعدة المحلية نفسها، ولا يُخزَّن شيء في الواجهة.
class CustomerProfileStore {
  CustomerProfileStore(this.store);

  final LocalEntityStore store;

  static const String _type = 'customer_profile';

  Map<String, dynamic> profile(String customerId) =>
      store.get(_type, customerId) ??
      <String, dynamic>{'id': customerId, 'name': '', 'favorites': <String>[], 'preferences': <String, dynamic>{}};

  Map<String, dynamic> updateProfile(
    String customerId, {
    String? name,
    String? phone,
    String? email,
    String? commercialName,
    String? taxNumber,
  }) {
    final Map<String, dynamic> current = profile(customerId);
    final Map<String, dynamic> next = <String, dynamic>{
      ...current,
      'name': ?name,
      'phone': ?phone,
      'email': ?email,
      'commercial_name': ?commercialName,
      'tax_number': ?taxNumber,
      'updated_at': DateTime.now().toIso8601String(),
    };
    final int version = ((current['version'] as num?)?.toInt() ?? 0) + 2;
    next['version'] = version;
    store.put(type: _type, id: customerId, payload: next, version: version);
    return next;
  }

  List<String> favorites(String customerId) {
    final Object? raw = profile(customerId)['favorites'];
    return raw is List ? raw.map((Object? e) => e.toString()).toList(growable: false) : const <String>[];
  }

  /// إضافة/إزالة من المفضلة — يُرجع الحالة بعد التغيير.
  bool toggleFavorite(String customerId, String productId) {
    final List<String> current = List<String>.from(favorites(customerId));
    final bool added = !current.contains(productId);
    if (added) {
      current.add(productId);
    } else {
      current.remove(productId);
    }
    final Map<String, dynamic> p = profile(customerId)..['favorites'] = current;
    final int version = ((p['version'] as num?)?.toInt() ?? 0) + 2;
    p['version'] = version;
    store.put(type: _type, id: customerId, payload: p, version: version);
    return added;
  }

  void savePreference(String customerId, String key, Object? value) {
    final Map<String, dynamic> p = profile(customerId);
    final Map<String, dynamic> prefs = <String, dynamic>{
      ...((p['preferences'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}),
      key: value,
    };
    p['preferences'] = prefs;
    final int version = ((p['version'] as num?)?.toInt() ?? 0) + 2;
    p['version'] = version;
    store.put(type: _type, id: customerId, payload: p, version: version);
  }

  /// سطور جاهزة للسلة من طلب سابق — «اطلب مرة أخرى».
  List<Map<String, dynamic>> reorderLines(Map<String, dynamic> order) {
    final Object? raw = order['items'] ?? order['lines'] ?? order['order_lines'];
    if (raw is! List) return const <Map<String, dynamic>>[];
    return raw.whereType<Map>().map((Map e) {
      final Map<String, dynamic> row = e.cast<String, dynamic>();
      return <String, dynamic>{
        'product_id': (row['product_id'] ?? row['variant_id'] ?? row['id'])?.toString(),
        'quantity': (row['quantity'] ?? row['qty'] ?? 1) as num? ?? 1,
        'unit_price': (row['unit_price'] ?? row['price_minor'] ?? row['price']) as num? ?? 0,
        'currency': (row['currency'] ?? 'YER').toString(),
      };
    }).toList(growable: false);
  }

  List<Map<String, dynamic>> reorderByOrderId(String orderId) {
    final Map<String, dynamic>? order = store.get('order', orderId);
    if (order == null) return const <Map<String, dynamic>>[];
    return reorderLines(order);
  }

  /// المنتجات التي اشتراها العميل فعلاً — أساس «منتجاتي» في حسابه.
  List<String> purchasedProductIds(String customerId) {
    final Set<String> ids = <String>{};
    for (final Map<String, dynamic> order in store.list('order')) {
      if ((order['customer_id'] ?? order['customerId'])?.toString() != customerId) continue;
      for (final Map<String, dynamic> line in reorderLines(order)) {
        final String? pid = line['product_id']?.toString();
        if (pid != null && pid.isNotEmpty) ids.add(pid);
      }
    }
    return ids.toList(growable: false);
  }
}

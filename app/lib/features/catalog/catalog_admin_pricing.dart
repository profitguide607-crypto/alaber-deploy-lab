part of 'catalog_admin_repository.dart';

mixin _CatalogAdminPricing on _CatalogAdminCore, _CatalogAdminOperations {
  Map<String, dynamic> _setPriceLocal(
    LocalEntityStore store,
    String companyId,
    String variantId,
    int amountMinor,
  ) {
    return store.database.transaction(() {
      final rows = store
          .list('admin_product')
          .where((row) => row['company_id']?.toString() == companyId);
      Map<String, dynamic>? product;
      Map<String, dynamic>? matched;
      for (final row in rows) {
        final variants =
            (row['variants'] as List?)?.whereType<Map>().map(
              (item) => item.cast<String, dynamic>(),
            ) ??
            const <Map<String, dynamic>>[];
        for (final variant in variants) {
          if (variant['id']?.toString() == variantId) {
            product = row;
            matched = variant;
            break;
          }
        }
        if (matched != null) break;
      }
      if (product == null || matched == null) {
        throw StateError('variant_not_found');
      }
      final variants = (product['variants'] as List).whereType<Map>().map((
        item,
      ) {
        final variant = item.cast<String, dynamic>();
        return variant['id']?.toString() == variantId
            ? {
                ...variant,
                'price_minor': amountMinor,
                'priceMinor': amountMinor,
              }
            : variant;
      }).toList();
      final updated = _productPayload(
        store,
        companyId,
        product['id'].toString(),
        {'variants': variants},
        current: {...product, 'variants': variants},
      );
      _putProduct(store, companyId, updated);
      store.put(
        type: 'admin_price',
        id: '$companyId:$variantId',
        payload: {
          'id': '$companyId:$variantId',
          'company_id': companyId,
          'variant_id': variantId,
          'amount_minor': amountMinor,
          'local_only': true,
        },
      );
      return {
        'id': '$companyId:$variantId',
        'variantId': variantId,
        'amountMinor': amountMinor,
        'amount_minor': amountMinor,
        'company_id': companyId,
        'local_only': true,
      };
    });
  }

  Map<String, dynamic> _publishLocal(
    LocalEntityStore store,
    String companyId,
    String productId,
  ) {
    final current =
        store.get('admin_product', '$companyId:$productId') ??
        store.get('product', productId);
    if (current == null) throw StateError('product_not_found');
    final published = {
      ...current,
      'status': 'active',
      'published': true,
      'local_only': true,
    };
    _putProduct(store, companyId, published);
    return published;
  }
}

part of 'catalog_admin_repository.dart';

mixin _CatalogAdminImageProjection on _CatalogAdminCore {
  void _refreshLocalProductImages(
    LocalEntityStore store,
    String companyId,
    String productId,
  ) {
    final current =
        store.get('admin_product', '$companyId:$productId') ??
        store.get('product', productId);
    if (current == null) return;
    _assertCachedProduct(companyId, current);
    final images =
        store
            .list('admin_image')
            .where(
              (row) => row['_scope']?.toString() == '$companyId:$productId',
            )
            .map((row) => Map<String, dynamic>.from(row))
            .toList()
          ..sort((a, b) {
            final primary = (b['is_primary'] == 1 ? 1 : 0).compareTo(
              a['is_primary'] == 1 ? 1 : 0,
            );
            if (primary != 0) return primary;
            final order = ((a['sort_order'] as num?)?.toInt() ?? 0).compareTo(
              (b['sort_order'] as num?)?.toInt() ?? 0,
            );
            return order != 0
                ? order
                : a['id'].toString().compareTo(b['id'].toString());
          });
    if (images.isNotEmpty && !images.any((image) => image['is_primary'] == 1)) {
      final promoted = images.first;
      promoted['is_primary'] = 1;
      promoted['isPrimary'] = true;
      store.put(
        type: 'admin_image',
        id: '$companyId:$productId:${promoted['id']}',
        payload: promoted,
      );
    }
    final cover = images.firstOrNull;
    final updated = {
      ...current,
      'images': images,
      'image_url': cover?['url'],
      'image_alt': cover?['alt_text'],
    };
    store.put(type: 'product', id: productId, payload: updated);
    final slug = current['slug']?.toString();
    if (slug != null && slug.isNotEmpty) {
      store.put(type: 'product_detail', id: slug, payload: updated);
    }
    store.put(
      type: 'admin_product',
      id: '$companyId:$productId',
      payload: updated,
    );
  }
}

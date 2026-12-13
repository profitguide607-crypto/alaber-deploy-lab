/// Pure display query over authoritative local rows. No writes or stock events.
abstract final class StorefrontQuery {
  static bool published(Map<String, dynamic> row) =>
      ![false, 0].contains(row['published']) &&
      !['draft', 'inactive', 'archived', 'deleted'].contains(row['state']) &&
      ![false, 0].contains(row['is_active']) &&
      ![
        'inactive',
        'archived',
        'deleted',
        'draft',
        'disabled',
      ].contains(row['status']) &&
      (row['status'] == null ||
          ['active', 'published'].contains(row['status']) ||
          row['published'] == true);

  static List<Map<String, dynamic>> filter(
    Iterable<Map<String, dynamic>> rows, {
    String? companyId,
    String? warehouseId,
    String? query,
    String? category,
    String? brand,
    int? minPriceMinor,
    int? maxPriceMinor,
    bool inStockOnly = false,
    String sort = 'newest',
  }) {
    final words = (query ?? '')
        .toLowerCase()
        .trim()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .toList();
    final result = rows.where((row) {
      final text =
          '${row['name_en'] ?? ''} ${row['name_ar'] ?? ''} ${row['sku'] ?? ''} ${row['brand_name'] ?? ''}'
              .toLowerCase();
      final price = row['price_minor'];
      return published(row) &&
          (companyId == null ||
              (row['company_id'] ?? row['companyId']) == companyId) &&
          (warehouseId == null ||
              (row['warehouse_id'] ?? row['warehouseId']) == warehouseId) &&
          words.every(text.contains) &&
          (category == null ||
              [
                row['category'],
                row['category_name'],
                row['category_slug'],
              ].contains(category)) &&
          (brand == null ||
              [
                row['brand'],
                row['brand_name'],
                row['brand_slug'],
              ].contains(brand)) &&
          (minPriceMinor == null || (price is int && price >= minPriceMinor)) &&
          (maxPriceMinor == null || (price is int && price <= maxPriceMinor)) &&
          (!inStockOnly ||
              ((row['in_stock'] == true || row['in_stock'] == 1) &&
                  ![false, 0].contains(row['availability_known'])));
    }).toList();
    int tie(Map<String, dynamic> a, Map<String, dynamic> b) =>
        '${a['id'] ?? a['slug']}'.compareTo('${b['id'] ?? b['slug']}');
    result.sort((a, b) {
      int compared;
      if (sort == 'price_asc' || sort == 'price_desc') {
        final x = a['price_minor'], y = b['price_minor'];
        // Unknown prices stay last in BOTH sort directions.
        if (x is! int || y is! int) {
          return x is int
              ? -1
              : y is int
              ? 1
              : tie(a, b);
        }
        compared = x.compareTo(y) * (sort == 'price_desc' ? -1 : 1);
      } else if (sort == 'name') {
        compared = '${a['name_ar'] ?? a['name_en'] ?? ''}'.compareTo(
          '${b['name_ar'] ?? b['name_en'] ?? ''}',
        );
      } else {
        final x = DateTime.tryParse(
          '${a['updated_at'] ?? a['created_at'] ?? ''}',
        );
        final y = DateTime.tryParse(
          '${b['updated_at'] ?? b['created_at'] ?? ''}',
        );
        if (x == null || y == null) {
          return x != null
              ? -1
              : y != null
              ? 1
              : tie(a, b);
        }
        compared = y.compareTo(x);
      }
      return compared == 0 ? tie(a, b) : compared;
    });
    return result;
  }
}

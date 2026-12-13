/// The product create command may insert prices in the same server transaction.
/// It is NOT a generic metadata draft and must never be silently queued/replayed.
enum CatalogProductCommand { create, update, price, publish }

class CatalogProductRequest {
  static const maxSafe = 9007199254740991;
  static bool identity(Object? value) =>
      value is String &&
      value.isNotEmpty &&
      value == value.trim() &&
      value.length <= 160;
  static bool amount(Object? value) =>
      value is int && value >= 0 && value <= maxSafe;

  static bool isoDate(Object? value) {
    if (value is! String ||
        !RegExp(
          r'^\d{4}-\d{2}-\d{2}(?:T(?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d(?:\.\d+)?(?:Z|[+-](?:[01]\d|2[0-3]):[0-5]\d)?)?$',
        ).hasMatch(value)) {
      return false;
    }
    final day = value.substring(0, 10);
    return DateTime.tryParse(value) != null &&
        DateTime.tryParse(day)?.toIso8601String().startsWith(day) == true;
  }

  static Map<String, dynamic> snapshot(
    CatalogProductCommand command,
    Map<String, dynamic> body,
  ) {
    void invalid() =>
        throw const FormatException('catalogue_product_request_invalid');
    final fields = switch (command) {
      CatalogProductCommand.create => const {
        'categoryId',
        'sku',
        'slug',
        'nameAr',
        'nameEn',
        'descriptionAr',
        'variants',
      },
      CatalogProductCommand.update => const {
        'categoryId',
        'sku',
        'slug',
        'nameAr',
        'nameEn',
        'descriptionAr',
      },
      CatalogProductCommand.price => const {'amountMinor'},
      CatalogProductCommand.publish => const <String>{},
    };
    if (body.keys.any((key) => !fields.contains(key))) invalid();
    if (command == CatalogProductCommand.update && body.isEmpty) invalid();
    if (command == CatalogProductCommand.price &&
        !amount(body['amountMinor'])) {
      invalid();
    }
    if (command == CatalogProductCommand.create &&
        !const [
          'categoryId',
          'sku',
          'slug',
          'nameAr',
          'variants',
        ].every(body.containsKey)) {
      invalid();
    }
    bool text(Object? value, int max, {int min = 0}) =>
        value is String && value.length <= max && value.trim().length >= min;
    if (body.containsKey('categoryId') &&
        (!identity(body['categoryId']) ||
            (body['categoryId'] as String).length > 80)) {
      invalid();
    }
    if (body.containsKey('sku') &&
        (!text(body['sku'], 80, min: 1) ||
            !RegExp(r'^[A-Za-z0-9._-]{1,80}$').hasMatch(body['sku']))) {
      invalid();
    }
    if (body.containsKey('slug') &&
        (!text(body['slug'], 120, min: 1) ||
            !RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$').hasMatch(body['slug']))) {
      invalid();
    }
    if (body.containsKey('nameAr') && !text(body['nameAr'], 160, min: 2)) {
      invalid();
    }
    if (body['nameEn'] != null && !text(body['nameEn'], 160)) invalid();
    if (body.containsKey('nameEn') &&
        body['nameEn'] == null &&
        command != CatalogProductCommand.update) {
      invalid();
    }
    if (body.containsKey('descriptionAr') &&
        !text(body['descriptionAr'], 4000)) {
      invalid();
    }
    final copy = Map<String, dynamic>.from(body);
    if (command == CatalogProductCommand.create) {
      final variants = body['variants'];
      if (variants is! List || variants.isEmpty || variants.length > 100) {
        invalid();
      }
      final skus = <String>{};
      final rows = <Map<String, dynamic>>[];
      for (final value in body['variants'] as List) {
        if (value is! Map<String, dynamic> ||
            value.keys.any(
              (key) => !const {
                'sku',
                'name',
                'priceMinor',
                'itemKind',
                'barcode',
                'qrCode',
                'manufactureDate',
                'expiryDate',
              }.contains(key),
            )) {
          invalid();
        }
        final row = Map<String, dynamic>.from(value as Map);
        if (!text(row['sku'], 80, min: 1) ||
            !RegExp(r'^[A-Za-z0-9._-]{1,80}$').hasMatch(row['sku']) ||
            !skus.add(row['sku']) ||
            !text(row['name'], 120, min: 1) ||
            (row.containsKey('priceMinor') && !amount(row['priceMinor'])) ||
            (row.containsKey('itemKind') &&
                !const [
                  'stock',
                  'service',
                  'bundle',
                ].contains(row['itemKind']))) {
          invalid();
        }
        for (final entry in {'barcode': 80, 'qrCode': 240}.entries) {
          if (row.containsKey(entry.key) &&
              !text(row[entry.key], entry.value)) {
            invalid();
          }
        }
        for (final key in ['manufactureDate', 'expiryDate']) {
          if (row.containsKey(key)) {
            final date = row[key];
            if (!isoDate(date)) invalid();
          }
        }
        rows.add(Map.unmodifiable(row));
      }
      copy['variants'] = List<Map<String, dynamic>>.unmodifiable(rows);
    }
    return Map.unmodifiable(copy);
  }
}

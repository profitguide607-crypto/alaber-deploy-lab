import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';

class CatalogReadCache {
  CatalogReadCache(this._ref);
  final Ref _ref;

  Future<void> write(String key, Object value) async {
    try {
      final database = await _ref.read(localDatabaseProvider.future);
      database.writeJsonCache(key, value);
      database.pruneCache();
    } on LocalWriteBlocked {
      rethrow;
    } catch (_) {
      // A local cache failure must not block the authoritative API response.
    }
  }

  Future<CachedJson?> read(String key) async {
    try {
      final database = await _ref.read(localDatabaseProvider.future);
      return database.readJsonCache(key);
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> productRow(Map<String, dynamic> row) => {
    'id': row['id'],
    'slug': row['slug'],
    'name_ar': row['name_ar'],
    'name_en': row['name_en'],
    'category_name': row['category_name'],
    'brand_name': row['brand_name'],
    'image_url': row['image_url'],
  };

  Map<String, dynamic> categoryRow(Map<String, dynamic> row) => {
    'id': row['id'],
    'slug': row['slug'],
    'name_ar': row['name_ar'],
    'name_en': row['name_en'],
  };

  Map<String, dynamic> productDetail(Map<String, dynamic> product) => {
    for (final key in [
      'id',
      'slug',
      'name_ar',
      'name_en',
      'description_ar',
      'category_name',
      'brand_name',
    ])
      if (product[key] != null) key: product[key],
    'variants': [
      for (final row
          in (product['variants'] as List? ?? const []).whereType<Map>())
        {
          for (final key in ['id', 'sku', 'name', 'item_kind'])
            if (row[key] != null) key: row[key],
        },
    ],
  };
}

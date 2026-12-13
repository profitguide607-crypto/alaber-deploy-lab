import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import 'catalog_repository.dart';

String storeFavoritesKey(String? userId, String? companyId) =>
    'store_favorites_v1:${Uri.encodeComponent(userId ?? 'visitor')}:${Uri.encodeComponent(companyId ?? 'workspace')}';

final storeFavoritesProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>((ref, key) async {
  final database = await ref.watch(localDatabaseProvider.future);
  final raw = database.appSetting(key);
  if (raw == null || raw.isEmpty) return const [];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    return decoded
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  } catch (_) {
    return const [];
  }
});

Future<void> toggleStoreFavorite(
  WidgetRef ref,
  String key,
  StoreProduct product,
) async {
  final database = await ref.read(localDatabaseProvider.future);
  final current = await ref.read(storeFavoritesProvider(key).future);
  final items = current.toList();
  final existing = items.indexWhere((item) => item['id'] == product.id);
  if (existing >= 0) {
    items.removeAt(existing);
  } else {
    items.add({
      'id': product.id,
      'slug': product.slug,
      'name_ar': product.nameAr,
      'name_en': product.nameEn,
      'image_url': product.imageUrl,
      'sku': product.sku,
    });
  }
  database.setAppSetting(key, jsonEncode(items));
  ref.invalidate(storeFavoritesProvider(key));
}

Future<void> removeStoreFavorite(
  WidgetRef ref,
  String key,
  String productId,
) async {
  final database = await ref.read(localDatabaseProvider.future);
  final current = await ref.read(storeFavoritesProvider(key).future);
  final items = current.where((item) => item['id'] != productId).toList();
  database.setAppSetting(key, jsonEncode(items));
  ref.invalidate(storeFavoritesProvider(key));
}

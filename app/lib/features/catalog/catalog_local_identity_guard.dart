import 'dart:convert';

/// Value-only uniqueness checks inside the caller's guarded local transaction.
/// No remapping IDs/SKUs, repairs, role changes, queue operations or side effects.
abstract final class CatalogLocalIdentityGuard {
  static void verify({
    required String company,
    required String? target,
    required String? sku,
    required String? slug,
    required Iterable<String> variantSkus,
    required Iterable<Map<String, dynamic>> rows,
  }) {
    final wanted = variantSkus.toSet();
    String? ownSignature;
    for (final row in rows) {
      final scopes = [
        row['company_id'],
        row['companyId'],
        row['_company'],
      ].where((v) => v != null).toSet();
      final scoped = scopes.length == 1 && scopes.single == company;
      if (scopes.length == 1 &&
          scopes.single is String &&
          (scopes.single as String).isNotEmpty &&
          scopes.single != company) {
        // The company cache is namespaced, but the product projection uses a
        // global ID. Never overwrite another company's row at the same ID.
        if (target != null && row['id'] == target) {
          throw StateError(
            'catalogue_identity_cross_company_id_requires_review',
          );
        }
        continue;
      }
      final variants = row['variants'];
      if (variants != null && variants is! List) {
        throw StateError('catalogue_identity_cache_requires_review');
      }
      final keys = <String>[];
      final variantIdentities = <String>[];
      for (final value in (variants as List?) ?? const []) {
        if (value is! Map || value['sku'] is! String) {
          throw StateError('catalogue_identity_cache_requires_review');
        }
        keys.add(value['sku'] as String);
        variantIdentities.add(jsonEncode([value['id'], value['sku']]));
      }
      if (target != null && row['id'] == target) {
        if (!scoped) {
          throw StateError('catalogue_identity_scope_requires_review');
        }
        final signature = jsonEncode([
          row['id'],
          row['sku'],
          row['slug'],
          [...variantIdentities]..sort(),
        ]);
        if (ownSignature != null && ownSignature != signature) {
          throw StateError('catalogue_identity_cache_requires_review');
        }
        ownSignature = signature;
        continue;
      }
      if ((sku != null && row['sku'] == sku) ||
          (slug != null && row['slug'] == slug) ||
          keys.any(wanted.contains)) {
        throw StateError(
          scoped
              ? 'catalogue_product_duplicate_requires_review'
              : 'catalogue_identity_scope_requires_review',
        );
      }
    }
  }
}

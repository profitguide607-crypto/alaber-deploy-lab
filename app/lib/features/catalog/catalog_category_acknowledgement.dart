/// Exact metadata-only category contract. A lost remote response is never
/// converted into an optimistic local identity or an outbox create.
class CatalogCategoryAcknowledgement {
  static Map<String, dynamic> draft(String company, Map<String, dynamic> body) {
    if (company.trim().isEmpty ||
        body.keys.any(
          (key) => !const {
            'slug',
            'nameAr',
            'nameEn',
            'company_id',
            'companyId',
            'sortOrder',
          }.contains(key),
        )) {
      throw const FormatException('catalogue_category_draft_invalid');
    }
    _scope(company, body);
    final slug = body['slug'];
    final name = body['nameAr'];
    final english = body['nameEn'];
    if (slug is! String ||
        slug.length > 80 ||
        !RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$').hasMatch(slug) ||
        name is! String ||
        name.trim().length < 2 ||
        name.length > 120 ||
        (english != null && (english is! String || english.length > 120))) {
      throw const FormatException('catalogue_category_fields_invalid');
    }
    final order = body['sortOrder'];
    if (order != null && (order is! int || order < 0 || order > 100000)) {
      throw const FormatException('catalogue_category_sort_invalid');
    }
    return Map.unmodifiable({
      'sortOrder': ?order,
      'slug': slug,
      'nameAr': name.trim(),
      if (english is String && english.trim().isNotEmpty)
        'nameEn': english.trim(),
    });
  }

  static void _scope(String company, Map<String, dynamic> row) {
    for (final key in ['company_id', 'companyId', '_company']) {
      if (row[key] != null && row[key] != company) {
        throw const FormatException('catalogue_category_scope_mismatch');
      }
    }
  }

  static Map<String, dynamic> verify(
    String company,
    Map<String, dynamic> expected,
    Object? response, {
    bool local = false,
  }) {
    if (company.trim().isEmpty ||
        response is! Map ||
        response.keys.any((key) => key is! String)) {
      throw const FormatException('catalogue_category_ack_invalid');
    }
    final row = Map<String, dynamic>.from(response);
    _scope(company, row);
    final id = row['id'];
    if (id is! String ||
        id.trim().isEmpty ||
        id != id.trim() ||
        row['slug'] != expected['slug'] ||
        (row['nameAr'] ?? row['name_ar']) != expected['nameAr'] ||
        (row['nameAr'] != null &&
            row['name_ar'] != null &&
            row['nameAr'] != row['name_ar']) ||
        (row['nameEn'] != null &&
            row['name_en'] != null &&
            row['nameEn'] != row['name_en']) ||
        (row['local_pending'] != null &&
            ![false, 0].contains(row['local_pending'])) ||
        (row['pending'] != null && ![false, 0].contains(row['pending'])) ||
        (!local && [true, 1].contains(row['local_only'])) ||
        [false, 0].contains(row['is_active'])) {
      throw const FormatException('catalogue_category_ack_mismatch');
    }
    final en = row['nameEn'] ?? row['name_en'];
    if (expected['nameEn'] != null && en != null && en != expected['nameEn']) {
      throw const FormatException('catalogue_category_ack_name_mismatch');
    }
    if (local && (row['company_id'] != company || row['local_only'] != true)) {
      throw const FormatException('catalogue_category_local_scope_missing');
    }
    // Server create currently returns id/slug/nameAr only. Missing nameEn is
    // not independently verified and is not invented as part of its reply.
    return Map.unmodifiable(row);
  }
}

/// Testable ordering only; supplied callbacks are not durable-storage evidence.
Future<Map<String, dynamic>> awaitCatalogCategoryCreate({
  required String company,
  required Map<String, dynamic> body,
  required bool Function() isCurrent,
  required Future<Map<String, dynamic>> Function(Map<String, dynamic>) send,
  required void Function(Map<String, dynamic>) cache,
}) async {
  final draft = CatalogCategoryAcknowledgement.draft(company, body);
  void check() {
    if (!isCurrent()) throw StateError('catalogue_category_context_changed');
  }

  check();
  final result = await send(draft);
  check();
  final row = CatalogCategoryAcknowledgement.verify(company, draft, result);
  cache(row);
  check();
  return row;
}

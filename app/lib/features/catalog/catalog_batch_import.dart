import 'dart:convert';

import 'catalog_product_request.dart';

/// Sequential product commands, not metadata autosave or an atomic batch.
/// A lost product/image response stops the batch with confirmed prefix retained.
class CatalogBatchImport {
  bool busy = false, reviewRequired = false;
  int completed = 0, attemptedRow = 0;
  String stage = 'idle';
  final List<String> _created = [];
  List<String> get createdIds => List.unmodifiable(_created);
  bool get blocked => busy || reviewRequired;

  static List<Map<String, dynamic>> prepare(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) throw const FormatException('catalogue_import_empty');
    final skus = <String>{}, slugs = <String>{}, variants = <String>{};
    final result = <Map<String, dynamic>>[];
    for (final raw in rows) {
      final body = Map<String, dynamic>.from(raw);
      final image = body.remove('imageUrl');
      if (image != null) {
        final uri = image is String ? Uri.tryParse(image) : null;
        if (uri == null ||
            uri.scheme != 'https' ||
            uri.host.isEmpty ||
            uri.userInfo.isNotEmpty ||
            uri.hasQuery ||
            uri.hasFragment) {
          throw const FormatException('catalogue_import_image_invalid');
        }
      }
      final sent = CatalogProductRequest.snapshot(
        CatalogProductCommand.create,
        body,
      );
      if (!skus.add(sent['sku']) || !slugs.add(sent['slug'])) {
        throw const FormatException('catalogue_import_duplicate_product');
      }
      for (final variant in sent['variants'] as List) {
        if (!variants.add(variant['sku'])) {
          throw const FormatException('catalogue_import_duplicate_variant');
        }
      }
      // Roundtrip prevents editing a row while another row is awaiting a reply.
      result.add(
        Map.unmodifiable(
          jsonDecode(jsonEncode({...sent, 'imageUrl': ?image}))
              as Map<String, dynamic>,
        ),
      );
    }
    return List.unmodifiable(result);
  }

  Future<void> run({
    required String company,
    required List<Map<String, dynamic>> rows,
    required bool Function() isCurrent,
    required Future<Map<String, dynamic>> Function(Map<String, dynamic>) create,
    required Future<Map<String, dynamic>> Function(String, String, String)
    image,
  }) async {
    if (blocked) throw StateError('catalogue_import_requires_review');
    if (!CatalogProductRequest.identity(company)) {
      throw const FormatException('catalogue_import_company_invalid');
    }
    final plan = prepare(rows); // Validate ALL rows before the first command.
    completed = 0;
    attemptedRow = 0;
    _created.clear();
    stage = 'preflight';
    busy = true;
    void current() {
      if (!isCurrent()) throw StateError('catalogue_import_context_changed');
    }

    void ack(Map<String, dynamic> row) {
      if (!CatalogProductRequest.identity(row['id']) ||
          [
            row['company_id'],
            row['companyId'],
            row['_company'],
          ].any((v) => v != null && v != company) ||
          [
            'local_pending',
            'pending',
            'requires_online_commit',
          ].any((k) => row[k] != null && row[k] != false && row[k] != 0)) {
        throw StateError('catalogue_import_ack_requires_review');
      }
    }

    try {
      for (final row in plan) {
        current();
        attemptedRow = completed + 1;
        stage = 'product';
        final body = Map<String, dynamic>.from(row);
        final url = body.remove('imageUrl') as String?;
        final created = await create(body);
        current();
        ack(created);
        final id = created['id'] as String;
        if (_created.contains(id)) {
          throw StateError('catalogue_import_duplicate_ack');
        }
        _created.add(id);
        if (url != null) {
          stage = 'image';
          final saved = await image(id, url, body['nameAr']);
          current();
          ack(saved);
          if (saved['url'] != url ||
              [
                saved['product_id'],
                saved['productId'],
              ].any((v) => v != null && v != id)) {
            throw StateError('catalogue_import_image_ack_requires_review');
          }
        }
        completed++;
      }
      stage = 'completed';
    } catch (_) {
      reviewRequired = true;
      rethrow;
    } finally {
      busy = false;
    }
  }
}

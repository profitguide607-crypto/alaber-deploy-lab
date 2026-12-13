import 'catalog_product_request.dart';

/// Verifies only fields the current service actually returns. An update field
/// list acknowledges the transaction, not an independent value readback.
class CatalogProductAcknowledgement {
  static Map<String, dynamic> verify(
    CatalogProductCommand command,
    String company,
    String? target,
    Map<String, dynamic> sent,
    Object? response, {
    required String currency,
  }) {
    Never invalid() =>
        throw const FormatException('catalogue_product_ack_mismatch');
    if (!CatalogProductRequest.identity(company) ||
        response is! Map ||
        response.keys.any((key) => key is! String)) {
      invalid();
    }
    final row = Map<String, dynamic>.from(response);
    for (final key in ['companyId', 'company_id', '_company']) {
      if (row[key] != null && row[key] != company) invalid();
    }
    for (final key in ['local_pending', 'pending', 'local_only']) {
      if (row[key] != null && row[key] != false && row[key] != 0) invalid();
    }
    void aliases(List<String> keys, Object? expected) {
      for (final key in keys) {
        if (row[key] != null && row[key] != expected) invalid();
      }
    }

    if (command != CatalogProductCommand.create &&
        !CatalogProductRequest.identity(target)) {
      invalid();
    }
    switch (command) {
      case CatalogProductCommand.create:
        if (!CatalogProductRequest.identity(row['id']) ||
            row['status'] != 'draft' ||
            row['currency'] != currency ||
            currency.isEmpty ||
            row['variants'] is! List) {
          invalid();
        }
        final expected = sent['variants'] as List;
        final received = row['variants'] as List;
        if (received.length != expected.length) invalid();
        final bySku = {for (final v in expected) (v as Map)['sku']: v};
        final seen = <String>{}, ids = <String>{};
        for (final value in received) {
          if (value is! Map ||
              !CatalogProductRequest.identity(value['id']) ||
              value['sku'] is! String ||
              !seen.add(value['sku']) ||
              !ids.add(value['id'])) {
            invalid();
          }
          for (final flag in ['local_pending', 'pending', 'local_only']) {
            if (value[flag] != null &&
                value[flag] != false &&
                value[flag] != 0) {
              invalid();
            }
          }
          final original = bySku[value['sku']];
          if (original == null ||
              value['priceMinor'] != original['priceMinor'] ||
              (value.containsKey('priceMinor') &&
                  !CatalogProductRequest.amount(value['priceMinor']))) {
            invalid();
          }
          for (final key in ['productId', 'product_id']) {
            if (value[key] != null && value[key] != row['id']) invalid();
          }
          for (final key in ['companyId', 'company_id']) {
            if (value[key] != null && value[key] != company) invalid();
          }
        }
        aliases(['productId', 'product_id'], row['id']);
      case CatalogProductCommand.update:
        if (row['productId'] != target || row['updatedFields'] is! List) {
          invalid();
        }
        aliases(['id', 'product_id'], target);
        final fields = row['updatedFields'] as List;
        if (fields.any((v) => v is! String) ||
            fields.toSet().length != fields.length ||
            fields.length != sent.length ||
            !fields.every(sent.containsKey)) {
          invalid();
        }
      case CatalogProductCommand.price:
        if (row['variantId'] != target ||
            row['amountMinor'] != sent['amountMinor'] ||
            !CatalogProductRequest.amount(row['amountMinor']) ||
            row['currency'] != currency ||
            currency.isEmpty ||
            row['validFrom'] is! String ||
            !RegExp(r'^\d{4}-\d{2}-\d{2}T.*(?:Z|[+-]\d{2}:\d{2})$')
                .hasMatch(row['validFrom']) ||
            !CatalogProductRequest.isoDate(row['validFrom'])) {
          invalid();
        }
        aliases(['variant_id'], target);
        aliases(['amount_minor'], row['amountMinor']);
      case CatalogProductCommand.publish:
        if (row['productId'] != target ||
            row['status'] != 'active' ||
            row['variantCount'] is! int ||
            row['variantCount'] < 1 ||
            row['variantCount'] > CatalogProductRequest.maxSafe) {
          invalid();
        }
        aliases(['id', 'product_id'], target);
    }
    return Map.unmodifiable({
      ...row,
      if (row['variants'] is List)
        'variants': List.unmodifiable([
          for (final v in row['variants'] as List)
            Map<String, dynamic>.unmodifiable(v as Map),
        ]),
      if (row['updatedFields'] is List)
        'updatedFields': List.unmodifiable(row['updatedFields'] as List),
    });
  }
}

/// Callback-only ordering seam: no repository fallback, queue, retry or ID mint.
Future<Map<String, dynamic>> awaitCatalogProductCommand({
  required CatalogProductCommand command,
  required String company,
  required String? target,
  required String currency,
  required Map<String, dynamic> body,
  required bool Function() isCurrent,
  required Future<Object?> Function(Map<String, dynamic>) send,
  required void Function(Map<String, dynamic>, Map<String, dynamic>) cache,
}) async {
  final sent = CatalogProductRequest.snapshot(command, body);
  void check() {
    if (!isCurrent()) throw StateError('catalogue_product_context_changed');
  }

  check();
  final response = await send(sent);
  check();
  final row = CatalogProductAcknowledgement.verify(
    command,
    company,
    target,
    sent,
    response,
    currency: currency,
  );
  cache(row, sent);
  check();
  return row;
}

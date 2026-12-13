part of 'local_database.dart';

// Only relationships whose local storage keys have been verified are
// enforced here. This is not a claim of full domain or media coverage.
void _validateIndependentCompanyDependencies(List<Map<String, Object?>> rows) {
  final active = <(String, String), Map<String, dynamic>>{};
  for (final row in rows) {
    if (row['deleted'] != 0) continue;
    active[(
      row['entity_type'] as String,
      row['entity_id'] as String,
    )] = (jsonDecode(row['payload_json'] as String) as Map)
        .cast<String, dynamic>();
  }
  final orderIds = <String, int>{};
  for (final entry in active.entries) {
    if (entry.key.$1 != 'order') continue;
    if (entry.value['id'] case final String id) {
      orderIds.update(id, (count) => count + 1, ifAbsent: () => 1);
    }
  }
  void requireReference(Map row, String field, String type) {
    final id = row[field];
    if (id == null || id == '') return;
    if (id is! String || !active.containsKey((type, id))) {
      throw StateError('company_archive_transaction_dependency_missing');
    }
  }

  for (final entry in active.entries) {
    final payload = entry.value;
    if (entry.key.$1 == 'order' || entry.key.$1 == 'local_sales_invoice') {
      requireReference(payload, 'warehouse_id', 'warehouse');
      requireReference(payload, 'customer_id', 'customer');
      for (final field in ['items', 'lines']) {
        final lines = payload[field];
        if (lines is List) {
          for (final line in lines.whereType<Map>()) {
            requireReference(line, 'product_id', 'product');
          }
        }
      }
    }
    if (entry.key.$1 == 'local_sales_invoice') {
      final order = payload['order_id'];
      if (order != null && (order is! String || orderIds[order] != 1)) {
        throw StateError('company_archive_transaction_dependency_missing');
      }
    }
    if (const {'purchase_invoice', 'purchase_return'}.contains(entry.key.$1) &&
        payload['posting_contract'] == 'functional_purchase_v2') {
      Never incompletePurchase() =>
          throw StateError('company_archive_purchase_evidence_missing');
      final journalId = payload['journal_id'];
      final journal = journalId is String
          ? active[('catalog_journal_entry', journalId)]
          : null;
      if (journal == null ||
          journal['id'] != journalId ||
          journal['currency'] != payload['functional_currency'] ||
          journal['total_debit'] is! int ||
          journal['total_debit'] != journal['total_credit'] ||
          journal['total_debit'] != payload['journal_total_minor']) {
        incompletePurchase();
      }
      final isReturn = entry.key.$1 == 'purchase_return';
      if (isReturn) {
        final invoice = payload['invoice_id'];
        final company = payload['company_id'];
        final original = invoice is String && company is String
            ? active[('purchase_invoice', '$company:$invoice')]
            : null;
        if (original == null ||
            original['id'] != invoice ||
            original['supplier_id'] != payload['supplier_id']) {
          incompletePurchase();
        }
      }
      final lines = payload['lines'];
      if (lines is! List || lines.isEmpty) incompletePurchase();
      final seen = <String>{};
      for (final line in lines) {
        if (line is! Map) incompletePurchase();
        final moveId = line['stock_move_id'];
        final move = moveId is String
            ? active[('catalog_stock_move', moveId)]
            : null;
        if (move == null ||
            moveId is! String ||
            !seen.add(moveId) ||
            move['document_journal_id'] != journalId ||
            move['posting_contract'] != payload['posting_contract'] ||
            move['kind'] != (isReturn ? 'issue' : 'receipt') ||
            move['currency'] != payload['functional_currency'] ||
            move['product_id'] != line['product_id'] ||
            move['warehouse_id'] != line['warehouse_id'] ||
            move['quantity'] != line['quantity'] ||
            move['total_cost_minor'] != line['inventory_base_minor']) {
          incompletePurchase();
        }
      }
    }
    if (entry.key.$1 == 'catalog_stock_move') {
      for (final (field, type) in const [
        ('warehouse_id', 'warehouse'),
        ('product_id', 'product'),
      ]) {
        final id = payload[field];
        if (id is! String || !active.containsKey((type, id))) {
          throw StateError('company_archive_stock_dependency_missing');
        }
      }
    }
    bool hasExternalMedia(Object? value, {bool media = false}) {
      if (value is Map) {
        return value.entries.any(
          (e) => hasExternalMedia(
            e.value,
            media:
                media ||
                RegExp(
                  r'image|photo|picture|cover|thumbnail|logo|avatar|attachment|video',
                  caseSensitive: false,
                ).hasMatch('${e.key}'),
          ),
        );
      }
      if (value is List) {
        return value.any((v) => hasExternalMedia(v, media: media));
      }
      return media &&
          value is String &&
          RegExp(
            r'^(https?:|file:|blob:|content:|asset:|assets/|/)',
            caseSensitive: false,
          ).hasMatch(value.trim());
    }

    if (hasExternalMedia(payload)) {
      throw StateError('company_archive_external_media_requires_review');
    }
  }
}

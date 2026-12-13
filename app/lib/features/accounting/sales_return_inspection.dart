/// Physical inspection is evidence, not a journal, refund or stock receipt.
abstract final class SalesReturnInspection {
  static const conditions = {'saleable', 'damaged', 'inspection_hold'};

  static Map<String, String> validate({
    required Iterable<Map> lines,
    required Map<String, String> classifications,
    required String note,
  }) {
    final ids = <String>{};
    for (final line in lines) {
      final id = line['product_id'];
      final quantity = line['quantity'];
      if (id is! String ||
          id.isEmpty ||
          !ids.add(id) ||
          quantity is! int ||
          quantity <= 0 ||
          quantity > 9007199254740991) {
        throw StateError('sales_return_inspection_lines_invalid');
      }
    }
    if (ids.isEmpty ||
        classifications.length != ids.length ||
        !ids.every(classifications.containsKey) ||
        !classifications.values.every(conditions.contains)) {
      throw StateError('sales_return_inspection_required');
    }
    final text = note.trim();
    if (text.length < 5 ||
        text.length > 500 ||
        RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]').hasMatch(text)) {
      throw StateError('sales_return_inspection_note_required');
    }
    return {for (final id in ids.toList()..sort()) id: classifications[id]!};
  }

  static void requireSaleable(Map<String, dynamic> row) {
    final raw = row['inspection'];
    final lines = row['lines'];
    if (lines is! List || lines.any((line) => line is! Map)) {
      throw StateError('sales_return_inspection_lines_invalid');
    }
    if (raw is! Map ||
        raw['conditions'] is! Map ||
        raw['actor_id'] is! String ||
        (raw['actor_id'] as String).trim().isEmpty ||
        DateTime.tryParse('${raw['inspected_at']}') == null) {
      throw StateError('sales_return_inspection_required');
    }
    final values = raw['conditions'] as Map;
    if (values.keys.any((k) => k is! String) ||
        values.values.any((v) => v is! String)) {
      throw StateError('sales_return_inspection_required');
    }
    final classified = validate(
      lines: lines.cast<Map>(),
      classifications: values.cast<String, String>(),
      note: '${raw['note'] ?? ''}',
    );
    if (classified.values.any((v) => v != 'saleable')) {
      // No policy/account/warehouse is invented for damaged or quarantined goods.
      throw StateError('sales_return_disposition_requires_approved_path');
    }
  }
}

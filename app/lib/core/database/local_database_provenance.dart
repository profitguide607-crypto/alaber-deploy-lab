part of 'local_database.dart';

extension LocalDatabaseProvenance on LocalDatabase {
  Map<String, int> inspectLegacyExperimentFootprint() {
    if (!isMaintenanceActive) throw StateError('تتطلب المراجعة وضع الصيانة');
    var explicit = 0, hints = 0, financial = 0;
    bool marked(Object? value) {
      if (value is List) return value.any(marked);
      if (value is Map) {
        if (value['demo_seed'] == true ||
            value['is_demo'] == true ||
            value['source'] == 'demo-seed' ||
            value['actor'] == 'demo-seed' ||
            value['actor_id'] == 'demo-seed') {
          return true;
        }
        return value.values.any(marked);
      }
      return false;
    }

    for (final row in _database.select(
      'SELECT entity_type,entity_id,payload_json FROM entity_records WHERE deleted=0',
    )) {
      final payload = jsonDecode(row['payload_json'] as String);
      final proven = marked(payload);
      final hint = '${row['entity_id']}'.contains('demo-');
      if (proven) {
        explicit++;
      } else if (hint) {
        hints++;
      }
      if ((proven || hint) &&
          RegExp(
            'invoice|journal|receipt|collection|purchase|stock',
            caseSensitive: false,
          ).hasMatch('${row['entity_type']}')) {
        financial++;
      }
    }
    return {
      'explicitRows': explicit,
      'referenceHints': hints,
      'financialRows': financial,
    };
  }
}

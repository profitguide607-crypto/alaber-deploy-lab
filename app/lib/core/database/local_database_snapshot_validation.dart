part of 'local_database.dart';

extension _SnapshotValidation on LocalDatabase {
  int _snapshotCount(String schema, String table) {
    final count =
        _database.select('SELECT count(*) AS n FROM $schema.$table').single['n']
            as int;
    if (count < 0 || count > _localBackupMaxRows) {
      throw const FormatException('عدد السجلات يتجاوز الحد الآمن');
    }
    return count;
  }

  void _validateSnapshotSchema(String schema) {
    final allowed = <String>{
      ..._snapshotBusinessTables,
      'local_schema_meta',
      'local_entity_registry',
      'app_settings',
      'sync_metadata',
    };
    final objects = _database.select(
      'SELECT type,name,tbl_name,sql FROM $schema.sqlite_schema',
    );
    for (final object in objects) {
      final name = '${object['name']}';
      if (name.startsWith('sqlite_') &&
          object['type'] == 'index' &&
          object['sql'] == null) {
        continue;
      }
      if (object['type'] == 'table' && allowed.contains(name)) {
        final expected = _database.select(
          'SELECT sql FROM main.sqlite_schema WHERE type=? AND name=?',
          ['table', name],
        );
        String normalized(Object? sql) =>
            '$sql'.replaceAll(RegExp(r'\s+'), ' ').trim();
        if (expected.length == 1 &&
            normalized(expected.single['sql']) == normalized(object['sql'])) {
          continue;
        }
      }
      if (object['type'] == 'index') {
        final expected = _database.select(
          'SELECT sql FROM main.sqlite_schema WHERE type=? AND name=?',
          ['index', name],
        );
        if (expected.length == 1 && expected.single['sql'] == object['sql']) {
          continue;
        }
      }
      throw const FormatException('النسخة تحتوي مخططاً أو شيفرة غير مسموح بها');
    }
    if (objects
            .where((r) => r['type'] == 'table')
            .map((r) => r['name'])
            .toSet()
            .difference(allowed)
            .isNotEmpty ||
        allowed
            .difference(
              objects
                  .where((r) => r['type'] == 'table')
                  .map((r) => '${r['name']}')
                  .toSet(),
            )
            .isNotEmpty) {
      throw const FormatException('جداول النسخة لا تطابق قاعدة التطبيق');
    }
    for (final table in allowed) {
      final current = _database.select('PRAGMA main.table_info($table)');
      final incoming = _database.select('PRAGMA $schema.table_info($table)');
      String shape(Iterable<Row> rows) => jsonEncode(
        rows.map((r) => [r['name'], r['type'], r['notnull'], r['pk']]).toList(),
      );
      if (shape(current) != shape(incoming)) {
        throw const FormatException('أعمدة النسخة غير متوافقة');
      }
    }
    final version = _database.select(
      "SELECT value FROM $schema.local_schema_meta WHERE key='schema_version'",
    );
    if (version.length != 1 ||
        '${version.single['value']}' != '$localSchemaVersion') {
      throw const FormatException('إصدار قاعدة النسخة غير متوافق');
    }
    if (_database
            .select('PRAGMA $schema.quick_check')
            .any((r) => r.values.first != 'ok') ||
        _database.select('PRAGMA $schema.foreign_key_check').isNotEmpty) {
      throw const FormatException('فشل فحص سلامة قاعدة النسخة');
    }
    var total = 0;
    for (final table in _snapshotBusinessTables) {
      total += _snapshotCount(schema, table);
      if (total > _localBackupMaxRows * 2) {
        throw const FormatException('حجم السجلات يتجاوز الحد الآمن');
      }
      for (final column in _localBackupColumns[table]!.where(
        (c) => c.endsWith('_json'),
      )) {
        if (_database
            .select(
              'SELECT 1 FROM $schema.$table WHERE length($column)>20971520 OR NOT json_valid($column) LIMIT 1',
            )
            .isNotEmpty) {
          throw const FormatException('محتوى السجلات غير صالح');
        }
      }
    }
    for (final type in _snapshotPrivateTypes) {
      for (final table in [
        'entity_records',
        'sync_operations',
        'sync_conflicts',
      ]) {
        if (_database.select(
          'SELECT 1 FROM $schema.$table WHERE entity_type=? LIMIT 1',
          [type],
        ).isNotEmpty) {
          throw const FormatException(
            'لا يجوز استعادة جلسات أو إعدادات اتصال من النسخة',
          );
        }
      }
    }
    if (_snapshotCount(schema, 'app_settings') != 0 ||
        _snapshotCount(schema, 'sync_metadata') != 0 ||
        _snapshotCount(schema, 'cache_entries') != 0) {
      throw const FormatException(
        'النسخة تتضمن إعدادات جهاز أو استجابات محفوظة غير مسموحة',
      );
    }
  }
}

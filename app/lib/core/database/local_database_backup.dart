part of 'local_database.dart';

const _localBackupFormat = 'alaber-local-business-backup';
const _localBackupVersion = 1;
const _localBackupMaxRows = 200000;
const _localBackupMaxSafeInt = 9007199254740991;

const _localBackupColumns = <String, List<String>>{
  'entity_records': [
    'entity_type',
    'entity_id',
    'version',
    'payload_json',
    'deleted',
    'updated_at_ms',
  ],
  'cache_entries': [
    'cache_key',
    'payload_json',
    'fetched_at_ms',
    'expires_at_ms',
  ],
  'sync_operations': [
    'operation_id',
    'entity_type',
    'entity_id',
    'operation',
    'payload_json',
    'request_hash',
    'status',
    'attempts',
    'last_error',
    'failure_class',
    'lease_until_ms',
    'next_attempt_at_ms',
    'created_at_ms',
    'updated_at_ms',
  ],
  'sync_conflicts': [
    'conflict_id',
    'operation_id',
    'entity_type',
    'entity_id',
    'local_json',
    'remote_json',
    'reason',
    'resolved_at_ms',
  ],
};

extension LocalDatabaseBackup on LocalDatabase {
  Map<String, Object?> createLocalBackupDocument() {
    final tables = <String, List<Map<String, Object?>>>{};
    for (final entry in _localBackupColumns.entries) {
      final where = entry.key == 'entity_records'
          ? " WHERE entity_type<>'session_user'"
          : '';
      final rows = _database.select('SELECT * FROM ${entry.key}$where');
      tables[entry.key] = rows
          .map((row) => {for (final column in entry.value) column: row[column]})
          .toList(growable: false);
    }
    return {
      'format': _localBackupFormat,
      'version': _localBackupVersion,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'localSchemaVersion': localSchemaVersion,
      'tables': tables,
    };
  }

  Map<String, int> inspectLocalBackupDocument(Object? document) {
    final tables = _validateLocalBackupDocument(document);
    return {for (final entry in tables.entries) entry.key: entry.value.length};
  }

  void restoreLocalBackupDocument(Object? document) {
    _assertWriteAllowed();
    final tables = _validateLocalBackupDocument(document);
    final sessionUsers = _database
        .select(
          "SELECT * FROM entity_records WHERE entity_type IN ('session_user','message_text','message_room','chat_audit','chat_reaction','assistant_chat_archive')",
        )
        .map(
          (row) => {
            for (final column in _localBackupColumns['entity_records']!)
              column: row[column],
          },
        )
        .toList(growable: false);
    _database.execute('BEGIN IMMEDIATE');
    try {
      for (final table in _localBackupColumns.keys) {
        _database.execute('DELETE FROM $table');
      }
      for (final entry in _localBackupColumns.entries) {
        final columns = entry.value;
        final marks = List.filled(columns.length, '?').join(',');
        final statement = _database.prepare(
          'INSERT INTO ${entry.key}(${columns.join(',')}) VALUES($marks)',
        );
        try {
          final rows = entry.key == 'entity_records'
              ? [
                  ...tables[entry.key]!.where(
                    (incoming) => !sessionUsers.any(
                      (old) =>
                          old['entity_type'] == incoming['entity_type'] &&
                          old['entity_id'] == incoming['entity_id'],
                    ),
                  ),
                  ...sessionUsers,
                ]
              : tables[entry.key]!;
          for (final row in rows) {
            final values = columns.map((column) => row[column]).toList();
            if (entry.key == 'sync_operations' &&
                row['status'] == SyncOperationStatus.sending) {
              values[columns.indexOf('status')] = SyncOperationStatus.pending;
              values[columns.indexOf('lease_until_ms')] = null;
            }
            statement.execute(values);
          }
        } finally {
          statement.close();
        }
      }
      // Preserve local device identity and seed markers, but restart server cursors
      // so restored state is reconciled against the next complete server pull.
      _database.execute(
        "DELETE FROM sync_metadata WHERE key<>'device_id' AND key NOT LIKE 'local_%'",
      );
      // Legacy JSON restores must obey the same quarantine as SQLite restores.
      setSyncMetadata('restore_review_required', 'yes');
      _database.execute('COMMIT');
    } catch (_) {
      _database.execute('ROLLBACK');
      rethrow;
    }
  }

  Map<String, List<Map<String, Object?>>> _validateLocalBackupDocument(
    Object? document,
  ) {
    if (document is! Map<String, dynamic> ||
        document['format'] != _localBackupFormat ||
        document['version'] != _localBackupVersion ||
        document['localSchemaVersion'] is! int ||
        (document['localSchemaVersion'] as int) < 1 ||
        (document['localSchemaVersion'] as int) > localSchemaVersion ||
        DateTime.tryParse('${document['createdAt']}') == null) {
      throw const FormatException('نسخة البيانات المحلية غير مدعومة أو تالفة');
    }
    final rawTables = document['tables'];
    if (rawTables is! Map<String, dynamic> ||
        rawTables.keys
            .toSet()
            .difference(_localBackupColumns.keys.toSet())
            .isNotEmpty ||
        _localBackupColumns.keys
            .toSet()
            .difference(rawTables.keys.toSet())
            .isNotEmpty) {
      throw const FormatException('مخطط النسخة المحلية غير صالح');
    }
    final result = <String, List<Map<String, Object?>>>{};
    for (final entry in _localBackupColumns.entries) {
      final rawRows = rawTables[entry.key];
      if (rawRows is! List || rawRows.length > _localBackupMaxRows) {
        throw FormatException('عدد صفوف ${entry.key} غير صالح');
      }
      final rows = <Map<String, Object?>>[];
      for (final rawRow in rawRows) {
        if (rawRow is! Map) {
          throw FormatException('صف غير صالح في ${entry.key}');
        }
        final row = rawRow.cast<String, Object?>();
        if (row.keys.toSet().difference(entry.value.toSet()).isNotEmpty ||
            entry.value.toSet().difference(row.keys.toSet()).isNotEmpty) {
          throw FormatException('أعمدة غير مطابقة في ${entry.key}');
        }
        _validateBackupRow(entry.key, row);
        rows.add(row);
      }
      result[entry.key] = rows;
    }
    return result;
  }

  void _validateBackupRow(String table, Map<String, Object?> row) {
    void text(String key, {bool nullable = false, int max = 4096}) {
      final value = row[key];
      if (nullable && value == null) return;
      if (value is! String || value.isEmpty || value.length > max) {
        throw FormatException('قيمة $key غير صالحة في $table');
      }
    }

    void integer(String key, {bool nullable = false}) {
      final value = row[key];
      if (nullable && value == null) return;
      if (value is! int || value < 0 || value > _localBackupMaxSafeInt) {
        throw FormatException('قيمة $key غير صالحة في $table');
      }
    }

    void json(String key) {
      text(key, max: 20 * 1024 * 1024);
      try {
        jsonDecode(row[key]! as String);
      } on FormatException {
        throw FormatException('JSON غير صالح في $table.$key');
      }
    }

    switch (table) {
      case 'entity_records':
        text('entity_type', max: 120);
        text('entity_id');
        if (row['entity_type'] == 'session_user') {
          throw const FormatException(
            'لا يجوز استيراد هوية جلسة من ملف النسخة',
          );
        }
        integer('version');
        json('payload_json');
        integer('deleted');
        if (row['deleted'] != 0 && row['deleted'] != 1) {
          throw const FormatException('حالة سجل غير صالحة');
        }
        integer('updated_at_ms');
      case 'cache_entries':
        text('cache_key');
        json('payload_json');
        integer('fetched_at_ms');
        integer('expires_at_ms');
      case 'sync_operations':
        text('operation_id', max: 300);
        text('entity_type', max: 120);
        text('entity_id');
        text('operation', max: 120);
        json('payload_json');
        text('request_hash', max: 256);
        text('status', max: 40);
        if (![
          SyncOperationStatus.pending,
          SyncOperationStatus.sending,
          SyncOperationStatus.applied,
          SyncOperationStatus.failed,
          SyncOperationStatus.deadLetter,
          SyncOperationStatus.conflict,
        ].contains(row['status'])) {
          throw const FormatException('حالة مزامنة غير مدعومة');
        }
        integer('attempts');
        text('last_error', nullable: true, max: 20000);
        text('failure_class', nullable: true, max: 120);
        integer('lease_until_ms', nullable: true);
        integer('next_attempt_at_ms', nullable: true);
        integer('created_at_ms');
        integer('updated_at_ms');
      case 'sync_conflicts':
        text('conflict_id', max: 500);
        text('operation_id', max: 300);
        text('entity_type', max: 120);
        text('entity_id');
        json('local_json');
        json('remote_json');
        text('reason', max: 4000);
        integer('resolved_at_ms', nullable: true);
    }
  }
}

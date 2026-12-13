part of 'local_database.dart';

const sqliteBackupMaxBytes = 60 * 1024 * 1024;
const _snapshotPrivateTypes = <String>{
  'session_user',
  'connect_config',
  'connect_status',
  'visitor_policy',
  'auth_session',
  'credential',
  'assistant_config',
  'whatsapp_config',
};
const _snapshotBusinessTables = <String>[
  'entity_records',
  'cache_entries',
  'sync_operations',
  'sync_conflicts',
];

extension LocalDatabaseSnapshot on LocalDatabase {
  int get businessRevision => _businessRevision;
  bool get isMaintenanceActive => _maintenanceLease != null;
  bool get requiresRestoreReview =>
      syncMetadata('restore_review_required') == 'yes';
  Object beginMaintenance() {
    if (_closed || _maintenanceLease != null) {
      throw StateError('صيانة أخرى قيد التنفيذ');
    }
    _assertWriteAllowed();
    _interruptedNetworkFence = _networkFenceToken;
    _networkFenceToken = Object();
    return _maintenanceLease = Object();
  }

  void endMaintenance(Object lease) {
    if (!identical(lease, _maintenanceLease)) {
      throw StateError('صيانة غير مطابقة');
    }
    _networkFenceToken = Object();
    _interruptedNetworkFence = null;
    _maintenanceLease = null;
  }

  void _requireMaintenance() {
    if (!isMaintenanceActive || _closed) {
      throw StateError('تتطلب العملية وضع الصيانة');
    }
  }

  Uint8List createSqliteBusinessSnapshot() {
    _requireMaintenance();
    if (_database
        .select("SELECT 1 FROM sync_operations WHERE status='sending' LIMIT 1")
        .isNotEmpty) {
      throw StateError('توجد مزامنة قيد الإرسال؛ انتظر اكتمالها');
    }
    final pageCount =
        _database.select('PRAGMA main.page_count').single.values.first as int;
    final pageSize =
        _database.select('PRAGMA main.page_size').single.values.first as int;
    if (pageCount * pageSize > sqliteBackupMaxBytes) {
      throw const FormatException(
        'قاعدة الجهاز تتجاوز حجم النسخة المدعوم؛ يلزم مسار نقل معتمد',
      );
    }
    return withSnapshotFile((engine, fs, uri) {
      // SQLite copies its live committed database, including locally embedded images.
      _database.execute('VACUUM main INTO ?', [uri]);
      final copy = engine.open(
        '/snapshot.sqlite',
        vfs: fs.name,
        mode: OpenMode.readWrite,
      );
      try {
        copy.execute('PRAGMA secure_delete=ON');
        copy.execute('PRAGMA trusted_schema=OFF');
        copy.execute('BEGIN IMMEDIATE');
        try {
          for (final type in _snapshotPrivateTypes) {
            copy.execute('DELETE FROM entity_records WHERE entity_type=?', [
              type,
            ]);
            copy.execute('DELETE FROM sync_operations WHERE entity_type=?', [
              type,
            ]);
            copy.execute('DELETE FROM sync_conflicts WHERE entity_type=?', [
              type,
            ]);
          }
          // Cache can contain authenticated responses; do not transfer it.
          copy.execute('DELETE FROM cache_entries');
          copy.execute('DELETE FROM sync_metadata');
          copy.execute(
            "DELETE FROM local_schema_meta WHERE key='visitor_principal_version'",
          );
          copy.execute('DELETE FROM app_settings');
          copy.execute('COMMIT');
        } catch (_) {
          copy.execute('ROLLBACK');
          rethrow;
        }
        copy.execute(
          'VACUUM',
        ); // deleted credential pages must not survive export
        if (copy
            .select('PRAGMA quick_check')
            .any((r) => r.values.first != 'ok')) {
          throw const FormatException('تعذر التحقق من قاعدة النسخة');
        }
      } finally {
        copy.close();
      }
      return snapshotBytes(fs, maxBytes: sqliteBackupMaxBytes);
    });
  }

  Map<String, Set<String>> sqliteSnapshotMediaReferences(Uint8List bytes) {
    _requireMaintenance();
    return _withAttachedSnapshot(bytes, (schema) {
      _validateSnapshotSchema(schema);
      final embedded = <String>{}, external = <String>{};
      void walk(Object? value, bool media) {
        if (value is Map) {
          for (final entry in value.entries) {
            walk(
              entry.value,
              media ||
                  RegExp(
                    r'image|photo|picture|cover|thumbnail|logo|avatar',
                    caseSensitive: false,
                  ).hasMatch('${entry.key}'),
            );
          }
        } else if (value is List) {
          for (final child in value) {
            walk(child, media);
          }
        } else if (value is String) {
          if (value.startsWith('data:image/')) {
            embedded.add(value);
          } else if (media &&
              value.isNotEmpty &&
              (value.startsWith('https://') ||
                  value.startsWith('http://') ||
                  value.startsWith('asset:') ||
                  value.startsWith('assets/') ||
                  value.startsWith('file:') ||
                  value.startsWith('blob:') ||
                  value.startsWith('content:') ||
                  value.startsWith('/') ||
                  RegExp(
                    r'\.(png|jpe?g|webp|gif)([?#].*)?$',
                    caseSensitive: false,
                  ).hasMatch(value))) {
            external.add(value);
          }
        }
      }

      for (final table in ['entity_records', 'sync_operations']) {
        for (final row in _database.select(
          'SELECT entity_type,payload_json FROM $schema.$table',
        )) {
          walk(
            jsonDecode(row['payload_json'] as String),
            '${row['entity_type']}'.contains('image'),
          );
        }
      }
      for (final row in _database.select(
        'SELECT entity_type,local_json,remote_json FROM $schema.sync_conflicts',
      )) {
        final media = '${row['entity_type']}'.contains('image');
        walk(jsonDecode(row['local_json'] as String), media);
        walk(jsonDecode(row['remote_json'] as String), media);
      }
      return {'embedded': embedded, 'external': external};
    });
  }

  Map<String, int> inspectSqliteBusinessSnapshot(Uint8List bytes) {
    _requireMaintenance();
    return _withAttachedSnapshot(bytes, (schema) {
      _validateSnapshotSchema(schema);
      return {
        for (final table in _snapshotBusinessTables)
          table: _snapshotCount(schema, table),
      };
    });
  }

  void restoreSqliteBusinessSnapshot(Uint8List bytes) {
    _requireMaintenance();
    _assertWriteAllowed();
    _withAttachedSnapshot(bytes, (schema) {
      _validateSnapshotSchema(schema);
      final protectedRows = _database
          .select(
            'SELECT * FROM entity_records WHERE '
            'entity_type IN (${List.filled(_snapshotPrivateTypes.length, '?').join(',')})',
            _snapshotPrivateTypes.toList(),
          )
          .map((r) => Map<String, Object?>.from(r))
          .toList();
      transaction(() {
        for (final table in _snapshotBusinessTables) {
          _database.execute('DELETE FROM $table');
          final columns = _database
              .select('PRAGMA main.table_info($table)')
              .map((r) => '"${r['name']}"')
              .join(',');
          _database.execute(
            'INSERT INTO main.$table($columns) SELECT $columns FROM $schema.$table',
          );
        }
        for (final row in protectedRows) {
          _database.execute(
            'INSERT INTO entity_records(entity_type,entity_id,version,payload_json,deleted,updated_at_ms) VALUES(?,?,?,?,?,?)',
            [
              row['entity_type'],
              row['entity_id'],
              row['version'],
              row['payload_json'],
              row['deleted'],
              row['updated_at_ms'],
            ],
          );
        }
        _database.execute(
          "UPDATE sync_operations SET status='pending',lease_until_ms=NULL WHERE status='sending'",
        );
        _database.execute(
          "DELETE FROM sync_metadata WHERE key IN ('sync_cursor','independently_restored_company_id')",
        );
        setSyncMetadata('restore_review_required', 'yes');
        setSyncMetadata(
          'last_sqlite_restore_at',
          DateTime.now().toUtc().toIso8601String(),
        );
      });
      return true;
    });
  }

  T _withAttachedSnapshot<T>(
    Uint8List bytes,
    T Function(String schema) action,
  ) {
    if (bytes.length < 100 ||
        bytes.length > sqliteBackupMaxBytes ||
        ascii.decode(bytes.sublist(0, 16), allowInvalid: true) !=
            'SQLite format 3\x00') {
      throw const FormatException('الملف الداخلي ليس قاعدة SQLite صالحة');
    }
    return withSnapshotFile((_, fs, uri) {
      writeSnapshotFile(fs, bytes);
      const schema = 'backup_input';
      final trusted = _database
          .select('PRAGMA trusted_schema')
          .single
          .values
          .first;
      _database.execute('PRAGMA trusted_schema=OFF');
      var attached = false;
      try {
        _database.execute('ATTACH DATABASE ? AS backup_input', [
          '$uri&mode=ro&immutable=1',
        ]);
        attached = true;
        return action(schema);
      } finally {
        if (attached) _database.execute('DETACH DATABASE backup_input');
        _database.execute(
          'PRAGMA trusted_schema=${trusted == 1 ? 'ON' : 'OFF'}',
        );
      }
    });
  }
}

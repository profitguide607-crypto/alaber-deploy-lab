import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqlite3/common.dart';
import 'package:crypto/crypto.dart' as crypto;

import '../sync/sync_models.dart';
import '../sync/address_outbox_protocol.dart';
import '../sync/commerce_outbox_protocol.dart';
import 'local_database_factory.dart';
import 'local_database_schema.dart';
import 'snapshot_memory_file.dart';

part 'local_database_cache.dart';
part 'local_database_maintenance.dart';
part 'local_database_backup.dart';
part 'local_database_transaction.dart';
part 'local_database_snapshot.dart';
part 'local_database_company_backup.dart';
part 'local_database_company_archive_dependencies.dart';
part 'local_database_snapshot_validation.dart';
part 'local_database_provenance.dart';
part 'local_database_lifecycle.dart';
part 'local_database_restore_review.dart';
part 'local_database_reconciliation.dart';
part 'local_database_write_guard.dart';
part 'local_database_sync_state.dart';
part 'local_database_address_outbox.dart';
part 'local_database_commerce_outbox.dart';
part 'local_database_operation_evidence.dart';
part 'local_database_inventory_review.dart';

const catalogCacheTtl = Duration(minutes: 15);
const catalogCacheMaxStale = Duration(days: 7);

class CachedJson {
  const CachedJson({
    required this.value,
    required this.fetchedAt,
    required this.isStale,
  });
  final Object? value;
  final DateTime fetchedAt;
  final bool isStale;
}

class LocalDatabase {
  LocalDatabase(this._database) {
    _maintenanceUpdates = _database.updatesSync.listen((_) {
      _businessRevision++;
    });
    _database.execute('''
      CREATE TABLE IF NOT EXISTS local_schema_meta (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL,
        updated_at_ms INTEGER NOT NULL
      )
    ''');
    final versionRows = _database.select(
      "SELECT value FROM local_schema_meta WHERE key='schema_version'",
    );
    final storedVersion = versionRows.isEmpty
        ? null
        : int.tryParse(versionRows.single['value'] as String);
    if (versionRows.isNotEmpty && storedVersion == null) {
      throw StateError('Invalid local schema version');
    }
    if (storedVersion != null && storedVersion > 2) {
      throw StateError('Unsupported local schema version: $storedVersion');
    }
    _database.execute(
      '''INSERT INTO local_schema_meta(key,value,updated_at_ms) VALUES('schema_version','2',?)
         ON CONFLICT(key) DO NOTHING''',
      [DateTime.now().toUtc().millisecondsSinceEpoch],
    );
    initializeLocalEntityRegistry(_database);
    _database.execute('''
      CREATE TABLE IF NOT EXISTS cache_entries (
        cache_key TEXT PRIMARY KEY,
        payload_json TEXT NOT NULL,
        fetched_at_ms INTEGER NOT NULL,
        expires_at_ms INTEGER NOT NULL
      )
    ''');
    _database.execute(
      'CREATE INDEX IF NOT EXISTS idx_cache_entries_fetched ON cache_entries(fetched_at_ms)',
    );
    _database.execute('''
      CREATE TABLE IF NOT EXISTS sync_metadata (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    _database.execute('''
      CREATE TABLE IF NOT EXISTS app_settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL,
        updated_at_ms INTEGER NOT NULL
      )
    ''');
    _database.execute('''
      CREATE TABLE IF NOT EXISTS sync_operations (
        operation_id TEXT PRIMARY KEY,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        operation TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        request_hash TEXT NOT NULL,
        status TEXT NOT NULL,
        attempts INTEGER NOT NULL DEFAULT 0,
        last_error TEXT,
        failure_class TEXT,
        lease_until_ms INTEGER,
        next_attempt_at_ms INTEGER,
        created_at_ms INTEGER NOT NULL,
        updated_at_ms INTEGER NOT NULL
      )
    ''');
    _database.execute(
      'CREATE INDEX IF NOT EXISTS idx_sync_operations_status ON sync_operations(status, created_at_ms)',
    );
    _ensureColumn('sync_operations', 'failure_class', 'TEXT');
    _ensureColumn('sync_operations', 'lease_until_ms', 'INTEGER');
    _ensureColumn('sync_operations', 'next_attempt_at_ms', 'INTEGER');
    if ((storedVersion ?? 2) < 2) {
      _database.execute(
        "UPDATE local_schema_meta SET value='2',updated_at_ms=? WHERE key='schema_version'",
        [DateTime.now().toUtc().millisecondsSinceEpoch],
      );
    }
    _database.execute(
      'CREATE INDEX IF NOT EXISTS idx_sync_operations_due ON sync_operations(status, next_attempt_at_ms, created_at_ms)',
    );
    _database.execute('''
      CREATE TABLE IF NOT EXISTS sync_conflicts (
        conflict_id TEXT PRIMARY KEY,
        operation_id TEXT NOT NULL,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        local_json TEXT NOT NULL,
        remote_json TEXT NOT NULL,
        reason TEXT NOT NULL,
        resolved_at_ms INTEGER
      )
    ''');
    _database.execute('''
      CREATE TABLE IF NOT EXISTS entity_records (
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        version INTEGER NOT NULL DEFAULT 0,
        payload_json TEXT NOT NULL,
        deleted INTEGER NOT NULL DEFAULT 0,
        updated_at_ms INTEGER NOT NULL,
        PRIMARY KEY(entity_type, entity_id)
      )
    ''');
    _initializeVisitorPrincipal();
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    _database.execute(
      'UPDATE sync_operations SET status=?, lease_until_ms=NULL, updated_at_ms=? WHERE status=? AND (lease_until_ms IS NULL OR lease_until_ms<=?)',
      [SyncOperationStatus.pending, now, SyncOperationStatus.sending, now],
    );
  }

  final CommonDatabase _database;
  bool _closed = false;
  int _businessRevision = 0;
  Object? _maintenanceLease;
  Object _networkFenceToken = Object();
  Object? _interruptedNetworkFence;
  late final StreamSubscription<SqliteUpdate> _maintenanceUpdates;

  void _ensureColumn(String table, String column, String definition) {
    final columns = _database.select('PRAGMA table_info($table)');
    if (columns.any((row) => row['name'] == column)) return;
    _database.execute('ALTER TABLE $table ADD COLUMN $column $definition');
  }

  static Future<LocalDatabase> open() async {
    final raw = await openLocalDatabase();
    try {
      return LocalDatabase(raw);
    } catch (_) {
      closeLocalDatabase(raw);
      rethrow;
    }
  }

  factory LocalDatabase.inMemoryForTest(CommonDatabase database) =>
      LocalDatabase(database);

  int get localSchemaVersion =>
      int.tryParse(
        _database
                .select(
                  "SELECT value FROM local_schema_meta WHERE key='schema_version'",
                )
                .single['value']
            as String,
      ) ??
      0;

  List<Map<String, Object?>> localEntityRegistryRows() => _database
      .select('SELECT * FROM local_entity_registry ORDER BY entity_type')
      .toList();

  void writeJsonCache(
    String key,
    Object? value, {
    DateTime? now,
    Duration ttl = catalogCacheTtl,
  }) {
    _assertWriteAllowed();
    final time = (now ?? DateTime.now()).toUtc();
    _database.execute(
      '''INSERT INTO cache_entries(cache_key,payload_json,fetched_at_ms,expires_at_ms)
         VALUES(?,?,?,?) ON CONFLICT(cache_key) DO UPDATE SET
         payload_json=excluded.payload_json,fetched_at_ms=excluded.fetched_at_ms,
         expires_at_ms=excluded.expires_at_ms''',
      [
        key,
        jsonEncode(value),
        time.millisecondsSinceEpoch,
        time.add(ttl).millisecondsSinceEpoch,
      ],
    );
  }

  void setSyncMetadata(String key, String value) {
    _assertWriteAllowed();
    if (key == visitorPrincipalMetadataKey) {
      final current = syncMetadata(key);
      if (current != null && current != value) {
        throw LocalWriteBlocked('visitor_identity_rebinding_requires_review');
      }
    }
    if (key == 'restore_review_required' &&
        value != 'yes' &&
        syncMetadata(key) == 'yes') {
      throw LocalWriteBlocked('reconnect_approval_not_implemented');
    }
    _database.execute(
      '''INSERT INTO sync_metadata(key,value) VALUES(?,?)
         ON CONFLICT(key) DO UPDATE SET value=excluded.value''',
      [key, value],
    );
  }

  String? syncMetadata(String key) {
    final rows = _database.select(
      'SELECT value FROM sync_metadata WHERE key=?',
      [key],
    );
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  String? appSetting(String key) {
    final rows = _database.select(
      'SELECT value FROM app_settings WHERE key=?',
      [key],
    );
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  void setAppSetting(String key, String value) {
    _assertWriteAllowed();
    _database.execute(
      '''INSERT INTO app_settings(key,value,updated_at_ms) VALUES(?,?,?)
         ON CONFLICT(key) DO UPDATE SET value=excluded.value,
         updated_at_ms=excluded.updated_at_ms''',
      [key, value, DateTime.now().toUtc().millisecondsSinceEpoch],
    );
  }

  String deviceId() {
    final existing = syncMetadata('device_id');
    if (existing != null && existing.isNotEmpty) return existing;
    final value =
        'device-${DateTime.now().toUtc().microsecondsSinceEpoch}-'
        '${Random.secure().nextInt(0x7fffffff).toRadixString(16)}';
    setSyncMetadata('device_id', value);
    return value;
  }

  static const visitorPrincipalMetadataKey = 'local_visitor_principal_v1';

  /// Additive, versioned metadata migration. An old database keeps its previous
  /// legacy guest principal forever; a NEW database gets an opaque independent
  /// identity. No user, cart, order, customer, scope or device ID is rewritten.
  void _initializeVisitorPrincipal() {
    transaction(() {
      final migration = _database.select(
        "SELECT value FROM local_schema_meta WHERE key='visitor_principal_version'",
      );
      if (migration.isNotEmpty && migration.single['value'] != '1') {
        throw StateError('unsupported_visitor_identity_version');
      }
      if (syncMetadata(visitorPrincipalMetadataKey) == null) {
        if (migration.isNotEmpty) {
          throw StateError('visitor_identity_review_required');
        }
        final device = syncMetadata('device_id');
        final id = device != null && device.isNotEmpty
            ? 'guest:$device'
            : 'guest:v1:${List.generate(32, (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';
        setSyncMetadata(visitorPrincipalMetadataKey, id);
      }
      visitorPrincipalId();
      _database.execute(
        '''INSERT INTO local_schema_meta(key,value,updated_at_ms)
           VALUES('visitor_principal_version','1',?) ON CONFLICT(key) DO NOTHING''',
        [DateTime.now().toUtc().millisecondsSinceEpoch],
      );
    });
  }

  /// Identity is not a credential or phone-ownership proof. Missing/corrupt
  /// metadata fails closed rather than silently selecting another guest scope.
  String visitorPrincipalId() {
    final value = syncMetadata(visitorPrincipalMetadataKey);
    final valid =
        value != null &&
        value.length <= 220 &&
        (value.startsWith('guest:v1:')
            ? RegExp(r'^guest:v1:[a-f0-9]{64}$').hasMatch(value)
            : RegExp(r'^guest:[A-Za-z0-9._:-]+$').hasMatch(value));
    if (!valid) throw StateError('visitor_identity_review_required');
    return value;
  }

  List<LocalSyncOperation> pendingSyncOperations({
    int limit = 50,
    String? excludedEntityType,
  }) {
    final rows = _database.select(
      '''SELECT sync_operations.*, COALESCE(entity_records.version, 0) AS version
         FROM sync_operations
         LEFT JOIN entity_records ON entity_records.entity_type=sync_operations.entity_type
           AND entity_records.entity_id=sync_operations.entity_id
         WHERE status IN (?,?) AND (next_attempt_at_ms IS NULL OR next_attempt_at_ms<=?)
         AND (? IS NULL OR sync_operations.entity_type<>?)
         ORDER BY sync_operations.rowid LIMIT ?''',
      [
        SyncOperationStatus.pending,
        SyncOperationStatus.failed,
        DateTime.now().toUtc().millisecondsSinceEpoch,
        excludedEntityType,
        excludedEntityType,
        limit,
      ],
    );
    return rows.map((row) {
      if (usesCanonicalSyncVersion(
        row['entity_type'] as String,
        row['payload_json'],
      )) {
        return LocalSyncOperation.fromRow(row);
      }
      return LocalSyncOperation.fromRow({
        ...row,
        'version': pinnedSyncOperationVersion(row) ?? 0,
      });
    }).toList();
  }

  int pendingSyncCount() {
    final row = _database
        .select(
          '''SELECT COUNT(*) AS count FROM sync_operations
         WHERE status IN (?,?) AND (next_attempt_at_ms IS NULL OR next_attempt_at_ms<=?)''',
          [
            SyncOperationStatus.pending,
            SyncOperationStatus.failed,
            DateTime.now().toUtc().millisecondsSinceEpoch,
          ],
        )
        .single;
    return (row['count']! as num).toInt();
  }

  bool hasOutstandingSyncOperation(String entityType, String entityId) {
    final rows = _database.select(
      '''SELECT 1 FROM sync_operations
         WHERE entity_type=? AND entity_id=?
           AND status IN (?,?,?,?,?) LIMIT 1''',
      [
        entityType,
        entityId,
        SyncOperationStatus.pending,
        SyncOperationStatus.sending,
        SyncOperationStatus.failed,
        SyncOperationStatus.conflict,
        SyncOperationStatus.deadLetter,
      ],
    );
    return rows.isNotEmpty;
  }

  void upsertEntityRecord({
    required String entityType,
    required String entityId,
    required int version,
    required Object payload,
    bool deleted = false,
    int? updatedAtMs,
  }) {
    _assertWriteAllowed();
    if (entityType == _syncEvidenceType) {
      throw StateError('sync_operation_evidence_reserved');
    }
    _database.execute(
      '''INSERT INTO entity_records(
           entity_type,entity_id,version,payload_json,deleted,updated_at_ms)
         VALUES(?,?,?,?,?,?)
         ON CONFLICT(entity_type,entity_id) DO UPDATE SET
           version=excluded.version,payload_json=excluded.payload_json,
           deleted=excluded.deleted,updated_at_ms=excluded.updated_at_ms''',
      [
        entityType,
        entityId,
        version,
        jsonEncode(payload),
        deleted ? 1 : 0,
        updatedAtMs ?? DateTime.now().toUtc().millisecondsSinceEpoch,
      ],
    );
  }

  Map<String, Object?>? entityRecord(String type, String id) {
    final rows = _database.select(
      'SELECT * FROM entity_records WHERE entity_type=? AND entity_id=?',
      [type, id],
    );
    return rows.isEmpty ? null : rows.first;
  }

  List<Map<String, Object?>> entityRecords(String type) => _database.select(
    'SELECT * FROM entity_records WHERE entity_type=? ORDER BY entity_id',
    [type],
  ).toList();

  void deleteEntity(String type, String id) {
    _assertWriteAllowed();
    _database.execute(
      'DELETE FROM entity_records WHERE entity_type=? AND entity_id=?',
      [type, id],
    );
  }
}

import 'dart:convert';

import 'local_database.dart';
import 'local_journal_period.dart';

class LocalEntityStore {
  const LocalEntityStore(this.database);

  final LocalDatabase database;

  static const legacyScope = 'legacy-v1';
  static const _scopePrefix = 'scope-v1';

  /// Encodes scope and id so arbitrary account/company ids cannot collide with
  /// the legacy unscoped key format.
  static String scopedId(String scope, String id) =>
      '$_scopePrefix:${base64Url.encode(utf8.encode(scope))}:${base64Url.encode(utf8.encode(id))}';

  static bool isScopedId(String id) => id.startsWith('$_scopePrefix:');

  /// Preserve old rows by copying them into an explicit legacy scope. The
  /// original rows remain in place and are never deleted by this migration.
  void migrateLegacyRecords(Iterable<String> types) {
    const marker = 'commerce_legacy_scope_migrated_v1';
    if (database.syncMetadata(marker) == 'done') return;
    for (final type in types) {
      for (final row in database.entityRecords(type)) {
        final id = row['entity_id']?.toString();
        if (id == null || id.isEmpty || isScopedId(id)) continue;
        final legacyId = scopedId(legacyScope, id);
        if (database.entityRecord(type, legacyId) != null) continue;
        database.upsertEntityRecord(
          entityType: type,
          entityId: legacyId,
          version: (row['version'] as num?)?.toInt() ?? 0,
          payload: jsonDecode(row['payload_json'] as String),
          deleted: row['deleted'] == 1,
          updatedAtMs: (row['updated_at_ms'] as num?)?.toInt(),
        );
      }
    }
    database.setSyncMetadata(marker, 'done');
  }

  void put({
    required String type,
    required String id,
    required Object payload,
    String? scope,
    int version = 1,
    bool deleted = false,
    int? updatedAtMs,
  }) {
    if ({'local_fiscal_close', 'local_fiscal_opening'}.contains(type) &&
        (deleted ||
            get(type, scope == null ? id : scopedId(scope, id)) != null)) {
      throw StateError('immutable_fiscal_document_requires_review');
    }
    if (type == 'catalog_journal_entry' && deleted) {
      throw StateError('immutable_journal_cannot_be_deleted');
    }
    if (type == 'catalog_journal_entry') {
      if (get(type, scope == null ? id : scopedId(scope, id)) != null) {
        throw StateError('immutable_journal_requires_reversal');
      }
      LocalJournalPeriod.assertOpen(list, payload);
    }
    final entityId = scope == null ? id : scopedId(scope, id);
    final current = database.entityRecord(type, entityId);
    final currentVersion = (current?['version'] as num?)?.toInt() ?? 0;
    if (database.hasOutstandingSyncOperation(type, entityId)) {
      return;
    }
    // الإصدار تصاعدي دائماً: تعديل ثانٍ بنفس رقم الإصدار كان يُهمَل بصمت
    // فيظن المستخدم أن الحفظ فشل. الآن كل كتابة تتقدّم إصداراً واحداً.
    final int nextVersion = version > currentVersion
        ? version
        : currentVersion + 1;
    database.upsertEntityRecord(
      entityType: type,
      entityId: entityId,
      version: nextVersion,
      payload: payload,
      deleted: deleted,
      updatedAtMs: updatedAtMs,
    );
  }

  void putAndQueue({
    required String type,
    required String id,
    required Object payload,
    String? scope,
    required String operationId,
    required String requestHash,
    String operation = 'upsert',
    int? version,
  }) {
    if ({'local_fiscal_close', 'local_fiscal_opening'}.contains(type)) {
      throw StateError('local_fiscal_documents_cannot_be_queued');
    }
    if (type == 'catalog_journal_entry' && operation != 'upsert') {
      throw StateError('immutable_journal_requires_reversal');
    }
    if (type == 'catalog_journal_entry') {
      if (get(type, scope == null ? id : scopedId(scope, id)) != null) {
        throw StateError('immutable_journal_requires_reversal');
      }
      LocalJournalPeriod.assertOpen(list, payload);
    }
    final entityId = scope == null ? id : scopedId(scope, id);
    final current = database.entityRecord(type, entityId);
    final currentVersion = (current?['version'] as num?)?.toInt() ?? 0;
    database.putAndQueueAtomic(
      entityType: type,
      entityId: entityId,
      payload: payload,
      operationId: operationId,
      operation: operation,
      requestHash: requestHash,
      version: version ?? currentVersion + 1,
    );
  }

  Map<String, dynamic>? get(String type, String id) {
    final row = database.entityRecord(type, id);
    if (row == null || row['deleted'] == 1) return null;
    return jsonDecode(row['payload_json'] as String).cast<String, dynamic>();
  }

  List<Map<String, dynamic>> list(String type) {
    return [
      for (final row in database.entityRecords(type))
        if (row['deleted'] != 1)
          jsonDecode(row['payload_json'] as String).cast<String, dynamic>(),
    ];
  }

  Map<String, dynamic>? getScoped(String type, String scope, String id) =>
      get(type, scopedId(scope, id));

  List<Map<String, dynamic>> listScoped(String type, String scope) => [
    for (final row in database.entityRecords(type))
      if (_scopeFromId(row['entity_id'].toString()) == scope &&
          row['deleted'] != 1)
        jsonDecode(row['payload_json'] as String).cast<String, dynamic>(),
  ];

  /// النطاق المفكوك لمعرّف سطر، أو null إن كان المعرّف غير مُنطَّق.
  static String? scopeOfId(String id) => _scopeFromId(id);

  static String? _scopeFromId(String id) {
    if (!isScopedId(id)) return null;
    final parts = id.split(':');
    if (parts.length != 3) return null;
    try {
      return utf8.decode(base64Url.decode(parts[1]));
    } catch (_) {
      return null;
    }
  }

  void remove(
    String type,
    String id, {
    String? scope,
    required String operationId,
    Object payload = const <String, dynamic>{},
  }) {
    if ({'local_fiscal_close', 'local_fiscal_opening'}.contains(type)) {
      throw StateError('immutable_fiscal_document_requires_review');
    }
    if (type == 'catalog_journal_entry') {
      throw StateError('immutable_journal_cannot_be_deleted');
    }
    final entityId = scope == null ? id : scopedId(scope, id);
    final current = database.entityRecord(type, entityId);
    database.putAndQueueAtomic(
      entityType: type,
      entityId: entityId,
      version: ((current?['version'] as num?)?.toInt() ?? 0) + 1,
      payload: payload,
      deleted: true,
      operationId: operationId,
      operation: 'delete',
      requestHash: '$type:$id:delete',
    );
  }
}

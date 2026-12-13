part of 'local_database.dart';

const _legacyDemoCompanyLabels = {
  'Y29tcGFueS1hbGFiZXI=': {'name_ar': 'شركة A', 'name_en': 'Company A'},
  'Y29tcGFueS1ub3ZhY2xlYXI=': {'name_ar': 'شركة B', 'name_en': 'Company B'},
};
const _legacyDemoBrandIds = {'YWxhYmVy', 'bm92YWNsZWFy'};
const _legacyDemoCatalogTypes = {
  'category',
  'brand',
  'product',
  'product_detail',
  'admin_product',
  'admin_image',
  'admin_price',
};

bool _containsLegacyDemoReference(Object? value) {
  if (value is List) return value.any(_containsLegacyDemoReference);
  if (value is Map) {
    return value.entries.any((entry) {
      final isCompanyField =
          entry.key == 'company_id' || entry.key == 'companyId';
      if (isCompanyField &&
          entry.value is String &&
          _legacyDemoCompanyLabels.containsKey(
            base64Encode(utf8.encode(entry.value as String)),
          )) {
        return true;
      }
      return _containsLegacyDemoReference(entry.value);
    });
  }
  return false;
}

bool _isLegacyDemoBrand(String type, String id) =>
    type == 'brand' &&
    _legacyDemoBrandIds.contains(base64Encode(utf8.encode(id.toLowerCase())));

extension LocalDatabaseMaintenance on LocalDatabase {
  /// Removes mutable local business/sync state while preserving local session
  /// identities, app settings, seed/import markers, and the device identity.
  ///
  /// Seed markers are removed deliberately. The caller may then run the
  /// normal local seed routine, which makes reset safe for review/offline
  /// workspaces as well as for a database with no seed configured.
  void resetLocalBusinessData({bool suspendSync = false}) {
    _assertWriteAllowed();
    final preserveReview = requiresRestoreReview;
    _database.execute('BEGIN IMMEDIATE');
    try {
      _database.execute(
        "DELETE FROM entity_records WHERE entity_type NOT IN ('session_user','device_identity_v1','device_identity_pending_v1','identity_device_audit_v1','message_text','message_room','chat_audit','chat_reaction','assistant_chat_archive')",
      );
      _database.execute('DELETE FROM cache_entries');
      _database.execute('DELETE FROM sync_conflicts');
      _database.execute('DELETE FROM sync_operations');
      _database.execute(
        "DELETE FROM sync_metadata WHERE key NOT IN ('device_id','local_visitor_principal_v1','local_workspace_import_v1','local_workspace_import_v2','catalog_prices_cleared_v1')",
      );
      if (preserveReview || suspendSync) {
        setSyncMetadata('restore_review_required', 'yes');
      }
      _database.execute('COMMIT');
    } catch (_) {
      _database.execute('ROLLBACK');
      rethrow;
    }
  }

  /// Removes the old bundled catalog payloads once, without touching users,
  /// catalog-management code, or unrelated local business and sync records.
  void purgeLegacyBundledCatalogs() {
    _assertWriteAllowed();
    const marker = 'legacy_demo_catalogs_purged_v1';
    if (syncMetadata(marker) == 'done') return;
    _database.execute('BEGIN IMMEDIATE');
    try {
      final rows = _database.select(
        'SELECT entity_type,entity_id,payload_json FROM entity_records',
      );
      for (final row in rows) {
        final type = row['entity_type'] as String;
        final id = row['entity_id'] as String;
        final payload = jsonDecode(row['payload_json'] as String);
        final encodedId = base64Encode(utf8.encode(id));
        if (type == 'company' &&
            _legacyDemoCompanyLabels.containsKey(encodedId)) {
          final label = _legacyDemoCompanyLabels[encodedId]!;
          if (payload is Map) {
            final updated = Map<String, dynamic>.from(payload);
            updated.addAll(label);
            if (updated.containsKey('name')) {
              updated['name'] = label['name_en'];
            }
            _database.execute(
              'UPDATE entity_records SET payload_json=? WHERE entity_type=? AND entity_id=?',
              [jsonEncode(updated), type, id],
            );
          }
          continue;
        }
        if (_legacyDemoCatalogTypes.contains(type) &&
            (_containsLegacyDemoReference(payload) ||
                _isLegacyDemoBrand(type, id))) {
          _database.execute(
            'DELETE FROM entity_records WHERE entity_type=? AND entity_id=?',
            [type, id],
          );
        }
      }

      final operations = _database.select(
        'SELECT operation_id,entity_type,entity_id,payload_json FROM sync_operations',
      );
      for (final row in operations) {
        final type = row['entity_type'] as String;
        final id = row['entity_id'] as String;
        final payload = jsonDecode(row['payload_json'] as String);
        if (_legacyDemoCatalogTypes.contains(type) &&
            (_containsLegacyDemoReference(payload) ||
                _isLegacyDemoBrand(type, id))) {
          _database.execute(
            'DELETE FROM sync_operations WHERE operation_id=?',
            [row['operation_id']],
          );
        }
      }
      final conflicts = _database.select(
        'SELECT conflict_id,entity_type,entity_id,local_json,remote_json FROM sync_conflicts',
      );
      for (final row in conflicts) {
        final type = row['entity_type'] as String;
        final id = row['entity_id'] as String;
        if (_legacyDemoCatalogTypes.contains(type) &&
            (_isLegacyDemoBrand(type, id) ||
                _containsLegacyDemoReference(
                  jsonDecode(row['local_json'] as String),
                ) ||
                _containsLegacyDemoReference(
                  jsonDecode(row['remote_json'] as String),
                ))) {
          _database.execute('DELETE FROM sync_conflicts WHERE conflict_id=?', [
            row['conflict_id'],
          ]);
        }
      }
      final caches = _database.select(
        'SELECT cache_key,payload_json FROM cache_entries',
      );
      for (final row in caches) {
        if (_containsLegacyDemoReference(
          jsonDecode(row['payload_json'] as String),
        )) {
          _database.execute('DELETE FROM cache_entries WHERE cache_key=?', [
            row['cache_key'],
          ]);
        }
      }
      final legacyCompanyToken = utf8.decode(base64Decode('YWxhYmVy'));
      final legacyImportKey = 'local_workspace_${legacyCompanyToken}_import_v1';
      _database.execute('DELETE FROM sync_metadata WHERE key IN (?,?,?,?)', [
        'local_workspace_import_v1',
        'local_workspace_import_v2',
        legacyImportKey,
        'local_workspace_seed_images_v1',
      ]);
      setSyncMetadata(marker, 'done');
      _database.execute('COMMIT');
    } catch (_) {
      _database.execute('ROLLBACK');
      rethrow;
    }
  }

  void enqueueSyncOperation({
    required String operationId,
    required String entityType,
    required String entityId,
    required String operation,
    required Object payload,
    required String requestHash,
    int? nowMs,
    int? operationVersion,
  }) {
    _assertWriteAllowed();
    if (entityType == _syncEvidenceType) {
      throw StateError('sync_operation_evidence_reserved');
    }
    final now = nowMs ?? DateTime.now().toUtc().millisecondsSinceEpoch;
    transaction(() {
      final exists = _assertOperationReusable(
        operationId,
        entityType: entityType,
        entityId: entityId,
        operation: operation,
        requestHash: requestHash,
        payload: payload,
      );
      if (exists) return;
      _captureOperationEvidence(
        id: operationId,
        type: entityType,
        entity: entityId,
        operation: operation,
        requestHash: requestHash,
        payload: payload,
        version:
            operationVersion ??
            (entityRecord(entityType, entityId)?['version'] as int?),
        now: now,
      );
      _database.execute(
        '''INSERT INTO sync_operations(
           operation_id,entity_type,entity_id,operation,payload_json,
           request_hash,status,attempts,created_at_ms,updated_at_ms)
         VALUES(?,?,?,?,?,?,?,?,?,?) ON CONFLICT(operation_id) DO NOTHING''',
        [
          operationId,
          entityType,
          entityId,
          operation,
          jsonEncode(payload),
          requestHash,
          SyncOperationStatus.pending,
          0,
          now,
          now,
        ],
      );
    });
  }

  void putAndQueueAtomic({
    required String entityType,
    required String entityId,
    required Object payload,
    required String operationId,
    required String operation,
    required String requestHash,
    int version = 0,
    bool deleted = false,
    int? nowMs,
  }) {
    _assertWriteAllowed();
    final now = nowMs ?? DateTime.now().toUtc().millisecondsSinceEpoch;
    if (entityType == _syncEvidenceType) {
      throw StateError('sync_operation_evidence_reserved');
    }
    transaction(() {
      final exists = _assertOperationReusable(
        operationId,
        entityType: entityType,
        entityId: entityId,
        operation: operation,
        requestHash: requestHash,
        payload: payload,
      );
      if (exists) return; // A retry never rewrites a newer local projection.
      if (!usesCanonicalSyncVersion(entityType, payload) &&
          (version < 1 ||
              version > 9007199254740991 ||
              version <=
                  ((entityRecord(entityType, entityId)?['version'] as int?) ??
                      0))) {
        throw StateError('sync_operation_version_must_advance');
      }
      _database.execute(
        '''INSERT INTO entity_records(
             entity_type,entity_id,version,payload_json,deleted,updated_at_ms)
           VALUES(?,?,?,?,?,?) ON CONFLICT(entity_type,entity_id) DO UPDATE SET
             version=excluded.version,payload_json=excluded.payload_json,
             deleted=excluded.deleted,updated_at_ms=excluded.updated_at_ms''',
        [
          entityType,
          entityId,
          version,
          jsonEncode(payload),
          deleted ? 1 : 0,
          now,
        ],
      );
      enqueueSyncOperation(
        operationId: operationId,
        entityType: entityType,
        entityId: entityId,
        operation: operation,
        payload: payload,
        requestHash: requestHash,
        nowMs: now,
        operationVersion: version,
      );
    });
  }

  bool _assertOperationReusable(
    String operationId, {
    required String entityType,
    required String entityId,
    required String operation,
    required String requestHash,
    required Object payload,
  }) {
    final rows = _database.select(
      '''SELECT entity_type,entity_id,operation,request_hash,payload_json
         FROM sync_operations WHERE operation_id=?''',
      [operationId],
    );
    if (rows.isNotEmpty &&
        (rows.single['entity_type'] != entityType ||
            rows.single['entity_id'] != entityId ||
            rows.single['operation'] != operation ||
            rows.single['request_hash'] != requestHash ||
            (!usesCanonicalSyncVersion(entityType, payload) &&
                _syncPayloadDigest(
                      jsonDecode(rows.single['payload_json'] as String),
                    ) !=
                    _syncPayloadDigest(payload)))) {
      throw StateError('Operation id was reused with a different payload');
    }
    return rows.isNotEmpty;
  }

  void clearLocalReviewBusinessData() {
    _assertWriteAllowed();
    resetLocalBusinessData();
  }
}

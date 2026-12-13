part of 'local_database.dart';

const _syncEvidenceType = 'sync_operation_evidence';
const _syncEvidenceProtocol = 'sync-operation-version-v1';

/// Immutable outbox-version evidence in the existing entity table. No SQL
/// schema change or backup-validator relaxation; snapshots copy these rows.
extension LocalDatabaseOperationEvidence on LocalDatabase {
  bool usesCanonicalSyncVersion(String type, Object? payload) {
    if (const ['address', 'cart_line'].contains(type)) return true;
    if (type != 'order') return false;
    try {
      final value = payload is String ? jsonDecode(payload) : payload;
      return value is! Map ||
          !const [
            'order_status',
            'shipment_status',
            'customer_receipt',
          ].contains(value['sync_action']);
    } catch (_) {
      return true;
    } // The canonical sender holds malformed legacy commands.
  }

  Object? _canonicalSyncValue(Object? value) {
    if (value is Map) {
      final keys = value.keys.map((k) => k.toString()).toList()..sort();
      return {for (final key in keys) key: _canonicalSyncValue(value[key])};
    }
    if (value is List) return value.map(_canonicalSyncValue).toList();
    return value;
  }

  String _syncPayloadDigest(Object? value) => crypto.sha256
      .convert(utf8.encode(jsonEncode(_canonicalSyncValue(value))))
      .toString();

  Map<String, dynamic>? _readOperationEvidence(String id) {
    final row = entityRecord(_syncEvidenceType, id);
    if (row == null || row['deleted'] != 0 || row['version'] != 1) return null;
    try {
      return (jsonDecode(row['payload_json'] as String) as Map)
          .cast<String, dynamic>();
    } catch (_) {
      return null;
    }
  }

  void _captureOperationEvidence({
    required String id,
    required String type,
    required String entity,
    required String operation,
    required String requestHash,
    required Object payload,
    required int? version,
    required int now,
  }) {
    if (usesCanonicalSyncVersion(type, payload) ||
        _snapshotPrivateTypes.contains(type)) {
      return;
    }
    // Missing historical evidence is not inferred from the latest entity.
    if (version == null || version < 1 || version > 9007199254740991) return;
    if (entityRecord(_syncEvidenceType, id) != null) {
      throw StateError('sync_operation_evidence_already_exists');
    }
    _database.execute(
      '''INSERT INTO entity_records(
      entity_type,entity_id,version,payload_json,deleted,updated_at_ms) VALUES(?,?,1,?,0,?)''',
      [
        _syncEvidenceType,
        id,
        jsonEncode({
          'protocol': _syncEvidenceProtocol,
          'operation_id': id,
          'entity_type': type,
          'entity_id': entity,
          'operation': operation,
          'request_hash': requestHash,
          'payload_digest': _syncPayloadDigest(payload),
          'operation_version': version,
          'immutable': true,
        }),
        now,
      ],
    );
  }

  /// Null means review is required, not permission to guess a version.
  int? pinnedSyncOperationVersion(Map<String, Object?> row) {
    final id = row['operation_id'];
    if (id is! String) return null;
    final evidence = _readOperationEvidence(id);
    if (evidence == null ||
        evidence['protocol'] != _syncEvidenceProtocol ||
        evidence['immutable'] != true ||
        evidence['operation_id'] != id ||
        evidence['entity_type'] != row['entity_type'] ||
        evidence['entity_id'] != row['entity_id'] ||
        evidence['operation'] != row['operation'] ||
        evidence['request_hash'] != row['request_hash']) {
      return null;
    }
    final version = evidence['operation_version'];
    if (version is! int || version < 1 || version > 9007199254740991) {
      return null;
    }
    try {
      if (evidence['payload_digest'] !=
          _syncPayloadDigest(jsonDecode(row['payload_json'] as String))) {
        return null;
      }
    } catch (_) {
      return null;
    }
    return version;
  }

  bool _hasEarlierUnsettledOperation(String id) => _database
      .select(
        '''
    SELECT 1 FROM sync_operations earlier JOIN sync_operations current
      ON earlier.entity_type=current.entity_type AND earlier.entity_id=current.entity_id
    WHERE current.operation_id=? AND earlier.rowid<current.rowid AND earlier.status<>? LIMIT 1''',
        [id, SyncOperationStatus.applied],
      )
      .isNotEmpty;

  bool holdUnprovenSyncOperation(String id) {
    _assertWriteAllowed();
    return transaction(() {
      final row = syncOperation(id);
      if (row == null ||
          usesCanonicalSyncVersion(
            '${row['entity_type']}',
            row['payload_json'],
          )) {
        return false;
      }
      if (pinnedSyncOperationVersion(row) != null) return false;
      if (!const ['pending', 'failed'].contains(row['status'])) return false;
      Object local;
      try {
        local = jsonDecode(row['payload_json'] as String);
      } catch (_) {
        local = {
          'invalid_json': true,
          'retained_payload_json': row['payload_json'],
        };
      }
      recordSyncConflict(
        conflictId: 'operation-evidence:$id',
        operationId: id,
        entityType: '${row['entity_type']}',
        entityId: '${row['entity_id']}',
        local: local,
        remote: const {'review_required': true, 'remote_state_known': false},
        reason: 'sync_operation_version_evidence_required',
      );
      markSyncResult(
        id,
        status: SyncOperationStatus.conflict,
        error: 'sync_operation_version_evidence_required',
      );
      return true;
    });
  }
}

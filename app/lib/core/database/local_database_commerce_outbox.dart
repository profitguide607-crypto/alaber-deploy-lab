part of 'local_database.dart';

extension LocalDatabaseCommerceOutbox on LocalDatabase {
  bool commerceNeedsReview(String actor, {String? exceptOperation}) {
    for (final row in _database.select(
      "SELECT operation_id,entity_id,payload_json,entity_type FROM sync_operations WHERE entity_type IN ('cart_line','order') AND status<>?",
      [SyncOperationStatus.applied],
    )) {
      if (row['operation_id'] == exceptOperation) continue;
      try {
        final p = jsonDecode(row['payload_json'] as String) as Map;
        if (row['entity_type'] == 'order' &&
            const [
              'order_status',
              'shipment_status',
              'customer_receipt',
            ].contains(p['sync_action'])) {
          continue;
        }
        final owner = p['owner_account_id'];
        if (owner != null) {
          if (owner == actor) return true;
          continue;
        }
        final key = row['entity_id'] as String;
        if (!key.startsWith('scope-v1:')) return true;
        final scope = utf8.decode(base64Url.decode(key.split(':')[1]));
        if (scope.startsWith('account=$actor;')) return true;
      } catch (_) {
        return true;
      }
    }
    return false;
  }

  bool commerceEntityUnsettled(String type, String id) => _database.select(
    'SELECT 1 FROM sync_operations WHERE entity_type=? AND entity_id=? AND status<>? LIMIT 1',
    [type, id, SyncOperationStatus.applied],
  ).isNotEmpty;
  List<LocalSyncOperation> pendingCommerceOperation(String id) {
    final rows = _database.select(
      '''SELECT s.*,COALESCE(e.version,0) AS version FROM sync_operations s
      LEFT JOIN entity_records e ON e.entity_type=s.entity_type AND e.entity_id=s.entity_id
      WHERE s.operation_id=? AND s.status IN (?,?) AND (s.next_attempt_at_ms IS NULL OR s.next_attempt_at_ms<=?)''',
      [
        id,
        SyncOperationStatus.pending,
        SyncOperationStatus.failed,
        DateTime.now().toUtc().millisecondsSinceEpoch,
      ],
    );
    return rows
        .map(
          (row) => LocalSyncOperation.fromRow({
            ...row,
            'version':
                usesCanonicalSyncVersion(
                  '${row['entity_type']}',
                  row['payload_json'],
                )
                ? row['version']
                : (pinnedSyncOperationVersion(row) ?? 0),
          }),
        )
        .toList();
  }

  bool claimCommerceSyncSend(String id) {
    _assertWriteAllowed();
    return transaction(() {
      final row = syncOperation(id);
      if (row == null ||
          (!usesCanonicalSyncVersion(
                '${row['entity_type']}',
                row['payload_json'],
              ) &&
              (pinnedSyncOperationVersion(row) == null ||
                  _hasEarlierUnsettledOperation(id)))) {
        return false;
      }
      final now = DateTime.now().toUtc().millisecondsSinceEpoch;
      _database.execute(
        "UPDATE sync_operations SET status=?,attempts=attempts+1,lease_until_ms=?,updated_at_ms=? WHERE operation_id=? AND entity_type IN ('cart_line','order') AND status IN (?,?) AND (next_attempt_at_ms IS NULL OR next_attempt_at_ms<=?)",
        [
          SyncOperationStatus.sending,
          now + 120000,
          now,
          id,
          SyncOperationStatus.pending,
          SyncOperationStatus.failed,
          now,
        ],
      );
      return (_database.select('SELECT changes() AS n').single['n'] as num)
              .toInt() ==
          1;
    });
  }

  void applyCommerceAcknowledgement(
    LocalSyncOperation op,
    SyncRemoteEntity remote,
  ) {
    _assertWriteAllowed();
    final original = jsonDecode(op.payloadJson) as Map;
    final c = original['_commerce_command'] as Map;
    final actor = c['actorId'] as String;
    if (op.entityType == 'cart_line') {
      applyRemoteEntity(
        entityType: op.entityType,
        entityId: op.entityId,
        version: op.version,
        payload: remote.payload,
        deleted: remote.deleted,
      );
      setSyncMetadata(
        'cart_revision_v1:$actor',
        (remote.payload as Map)['_commerce_ack_revision'] as String,
      );
      return;
    }
    final result = remote.payload as Map;
    final actualId = result['id'] as String;
    final prefix = op.entityId.split(':').take(2).join(':');
    final confirmed = '$prefix:${base64Url.encode(utf8.encode(actualId))}';
    if (!hasOutstandingSyncOperation('order', confirmed)) {
      applyRemoteEntity(
        entityType: 'order',
        entityId: confirmed,
        version: op.version,
        payload: {
          ...result,
          'idempotency_key': op.id,
          'recognition_policy': (c['request'] as Map)['recognitionPolicy'],
        },
      );
    }
    if (confirmed != op.entityId) deleteEntity('order', op.entityId);
    final versions = original['_reviewed_versions'] as Map;
    for (final entry in versions.entries) {
      final entityId =
          '$prefix:${base64Url.encode(utf8.encode(entry.key as String))}';
      final row = entityRecord('cart_line', entityId);
      if (row != null &&
          row['version'] == entry.value &&
          !commerceEntityUnsettled('cart_line', entityId)) {
        deleteEntity('cart_line', entityId);
      }
    }
    // The server cart was consumed: next new intent requires a fresh GET revision.
    setSyncMetadata('cart_revision_v1:$actor', '');
  }
}

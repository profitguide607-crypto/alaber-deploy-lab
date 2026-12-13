part of 'local_database.dart';

extension LocalDatabaseAddressOutbox on LocalDatabase {
  bool claimAddressSyncSend(String operationId) {
    _assertWriteAllowed();
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    _database.execute(
      'UPDATE sync_operations SET status=?,attempts=attempts+1,lease_until_ms=?,updated_at_ms=? WHERE operation_id=? AND entity_type=? AND status IN (?,?) AND (next_attempt_at_ms IS NULL OR next_attempt_at_ms<=?)',
      [
        SyncOperationStatus.sending,
        now + 120000,
        now,
        operationId,
        'address',
        SyncOperationStatus.pending,
        SyncOperationStatus.failed,
        now,
      ],
    );
    return (_database.select('SELECT changes() AS n').single['n'] as num)
            .toInt() ==
        1;
  }

  bool addressHasUnsettledOperation(String entityId) => _database.select(
    'SELECT 1 FROM sync_operations WHERE entity_type=? AND entity_id=? AND status<>? LIMIT 1',
    ['address', entityId, SyncOperationStatus.applied],
  ).isNotEmpty;

  /// Match the logical ID, including old deletes that did not put id in payload.
  /// Do not rewrite IDs/hashes or guess that an unacknowledged request failed remotely.
  bool addressNeedsDeliveryReview(String id) {
    for (final row in _database.select(
      'SELECT entity_id,payload_json FROM sync_operations WHERE entity_type=? AND status<>?',
      ['address', SyncOperationStatus.applied],
    )) {
      final key = row['entity_id'] as String;
      if (key == id) return true;
      if (key.startsWith('scope-v1:')) {
        try {
          if (utf8.decode(base64Url.decode(key.split(':').last)) == id) {
            return true;
          }
        } catch (_) {
          /* retain original record */
        }
      }
      try {
        if ((jsonDecode(row['payload_json'] as String) as Map)['id'] == id) {
          return true;
        }
      } catch (_) {
        /* no repair or deletion */
      }
    }
    return false;
  }
}

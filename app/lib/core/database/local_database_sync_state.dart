part of 'local_database.dart';

extension LocalDatabaseSyncState on LocalDatabase {
  /// Conditional generic send claim; canonical address/commerce claims stay separate.
  bool claimGenericSyncSend(String operationId) {
    _assertWriteAllowed();
    return transaction(() {
      final operation = syncOperation(operationId);
      if (operation == null || pinnedSyncOperationVersion(operation) == null) {
        return false;
      }
      final now = DateTime.now().toUtc().millisecondsSinceEpoch;
      _database.execute(
        '''UPDATE sync_operations
      SET status=?,attempts=attempts+1,lease_until_ms=?,updated_at_ms=?
      WHERE operation_id=? AND entity_type NOT IN ('address','cart_line','order')
      AND status IN (?,?) AND (next_attempt_at_ms IS NULL OR next_attempt_at_ms<=?)
      AND (lease_until_ms IS NULL OR lease_until_ms<=?)
      AND NOT EXISTS(SELECT 1 FROM sync_operations previous
        WHERE previous.entity_type=sync_operations.entity_type AND previous.entity_id=sync_operations.entity_id
          AND previous.rowid<sync_operations.rowid AND previous.status<>?)
      AND NOT EXISTS(SELECT 1 FROM sync_conflicts c WHERE c.resolved_at_ms IS NULL
        AND (c.operation_id=sync_operations.operation_id OR
          (c.entity_type=sync_operations.entity_type AND c.entity_id=sync_operations.entity_id)))''',
        [
          SyncOperationStatus.sending,
          now + 120000,
          now,
          operationId,
          SyncOperationStatus.pending,
          SyncOperationStatus.failed,
          now,
          now,
          SyncOperationStatus.applied,
        ],
      );
      return (_database.select('SELECT changes() AS n').single['n'] as num)
              .toInt() ==
          1;
    });
  }

  /// R177: عدد التعارضات غير المحلولة لبطاقة حالة المزامنة (قراءة فقط).
  int unresolvedConflictCount() => (_database
          .select('SELECT COUNT(*) AS n FROM sync_conflicts WHERE resolved_at_ms IS NULL')
          .single['n'] as num)
      .toInt();

  void markSyncSending(String operationId) {
    _assertWriteAllowed();
    _database.execute(
      '''UPDATE sync_operations
         SET status=?, attempts=attempts+1, lease_until_ms=?, updated_at_ms=?
         WHERE operation_id=?''',
      [
        SyncOperationStatus.sending,
        DateTime.now()
            .toUtc()
            .add(const Duration(minutes: 2))
            .millisecondsSinceEpoch,
        DateTime.now().toUtc().millisecondsSinceEpoch,
        operationId,
      ],
    );
  }

  void markSyncResult(
    String operationId, {
    required String status,
    String? error,
  }) {
    _assertWriteAllowed();
    _database.execute(
      '''UPDATE sync_operations SET status=?, last_error=?, failure_class=NULL,
         lease_until_ms=NULL, next_attempt_at_ms=NULL, updated_at_ms=?
         WHERE operation_id=?''',
      [
        status,
        error,
        DateTime.now().toUtc().millisecondsSinceEpoch,
        operationId,
      ],
    );
  }

  Map<String, Object?>? syncOperation(String operationId) {
    final rows = _database.select(
      'SELECT * FROM sync_operations WHERE operation_id=?',
      [operationId],
    );
    return rows.isEmpty ? null : rows.first;
  }

  void retrySyncOperation(String operationId) {
    _assertWriteAllowed();
    _database.execute(
      '''UPDATE sync_operations SET status=?, last_error=NULL, failure_class=NULL,
      lease_until_ms=NULL, next_attempt_at_ms=NULL, updated_at_ms=?
      WHERE operation_id=? AND status IN (?,?)''',
      [
        SyncOperationStatus.pending,
        DateTime.now().toUtc().millisecondsSinceEpoch,
        operationId,
        SyncOperationStatus.failed,
        SyncOperationStatus.deadLetter,
      ],
    );
  }

  void markSyncRetry(
    String operationId, {
    required String error,
    required String failureClass,
    required int nextAttemptAtMs,
    bool deadLetter = false,
  }) {
    _assertWriteAllowed();
    _database.execute(
      '''UPDATE sync_operations SET status=?, last_error=?, failure_class=?, lease_until_ms=NULL,
         next_attempt_at_ms=?, updated_at_ms=? WHERE operation_id=?''',
      [
        deadLetter
            ? SyncOperationStatus.deadLetter
            : SyncOperationStatus.failed,
        error,
        failureClass,
        nextAttemptAtMs,
        DateTime.now().toUtc().millisecondsSinceEpoch,
        operationId,
      ],
    );
  }

  void recordSyncConflict({
    required String conflictId,
    required String operationId,
    required String entityType,
    required String entityId,
    required Object local,
    required Object remote,
    required String reason,
  }) {
    _assertWriteAllowed();
    _database.execute(
      '''INSERT OR REPLACE INTO sync_conflicts(
           conflict_id,operation_id,entity_type,entity_id,local_json,
           remote_json,reason,resolved_at_ms)
         VALUES(?,?,?,?,?,?,?,NULL)''',
      [
        conflictId,
        operationId,
        entityType,
        entityId,
        jsonEncode(local),
        jsonEncode(remote),
        reason,
      ],
    );
  }

  Map<String, Object?>? syncConflict(String conflictId) {
    final rows = _database.select(
      'SELECT * FROM sync_conflicts WHERE conflict_id=?',
      [conflictId],
    );
    return rows.isEmpty ? null : rows.first;
  }

  void applyRemoteEntity({
    required String entityType,
    required String entityId,
    required int version,
    required Object payload,
    bool deleted = false,
  }) {
    _assertWriteAllowed();
    upsertEntityRecord(
      entityType: entityType,
      entityId: entityId,
      version: version,
      payload: payload,
      deleted: deleted,
    );
  }
}

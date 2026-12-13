class LocalSyncOperation {
  const LocalSyncOperation({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.operation,
    required this.payloadJson,
    required this.version,
    required this.requestHash,
    required this.status,
    required this.attempts,
    required this.createdAtMs,
    required this.updatedAtMs,
    this.lastError,
  });

  final String id;
  final String entityType;
  final String entityId;
  final String operation;
  final String payloadJson;
  final int version;
  final String requestHash;
  final String status;
  final int attempts;
  final int createdAtMs;
  final int updatedAtMs;
  final String? lastError;

  factory LocalSyncOperation.fromRow(Map<String, Object?> row) {
    return LocalSyncOperation(
      id: row['operation_id']! as String,
      entityType: row['entity_type']! as String,
      entityId: row['entity_id']! as String,
      operation: row['operation']! as String,
      payloadJson: row['payload_json']! as String,
      version: (row['version']! as num).toInt(),
      requestHash: row['request_hash']! as String,
      status: row['status']! as String,
      attempts: (row['attempts']! as num).toInt(),
      createdAtMs: (row['created_at_ms']! as num).toInt(),
      updatedAtMs: (row['updated_at_ms']! as num).toInt(),
      lastError: row['last_error'] as String?,
    );
  }
}

abstract final class SyncOperationStatus {
  static const pending = 'pending';
  static const sending = 'sending';
  static const applied = 'applied';
  static const failed = 'failed';
  static const deadLetter = 'dead_letter';
  static const conflict = 'conflict';
}

class SyncRemoteEntity {
  const SyncRemoteEntity({
    required this.entityType,
    required this.entityId,
    required this.version,
    required this.payload,
    this.deleted = false,
  });
  final String entityType;
  final String entityId;
  final int version;
  final Map<String, dynamic> payload;
  final bool deleted;
}

class SyncPushResult {
  const SyncPushResult.applied({this.remote})
    : status = SyncOperationStatus.applied,
      conflict = null,
      error = null,
      failureClass = SyncFailureClass.transient;
  const SyncPushResult.failed(String message, {this.failureClass = SyncFailureClass.transient})
    : status = SyncOperationStatus.failed,
      conflict = null,
      error = message,
      remote = null;
  const SyncPushResult.conflicted({required this.remote, required this.conflict})
    : status = SyncOperationStatus.conflict,
      error = null,
      failureClass = SyncFailureClass.conflict;
  final String status;
  final SyncRemoteEntity? remote;
  final SyncRemoteEntity? conflict;
  final String? error;
  final String failureClass;
}

abstract final class SyncFailureClass {
  static const transient = 'transient';
  static const permanent = 'permanent';
  static const auth = 'auth';
  static const conflict = 'conflict';
}

class SyncPullResult {
  const SyncPullResult({required this.nextCursor, required this.entities});
  final String? nextCursor;
  final List<SyncRemoteEntity> entities;
}

import 'dart:convert';

import '../database/local_database.dart';
import 'sync_models.dart';

abstract interface class SyncTransport {
  Future<SyncPushResult> push({
    required String deviceId,
    required LocalSyncOperation operation,
  });

  Future<SyncPullResult> pull({
    required String deviceId,
    required String? cursor,
  });
}

class SyncRunResult {
  const SyncRunResult({
    required this.pushed,
    required this.pulled,
    required this.conflicts,
    required this.failed,
    this.pullAcknowledged = false,
  });
  final int pushed;
  final int pulled;
  final int conflicts;
  final int failed;
  final bool pullAcknowledged;
}

/// Local-first coordinator for the authenticated server transport.
class SyncEngine {
  SyncEngine(
    this.database,
    this.transport, {
    this.isCurrent,
    this.canPushOperation,
    this.cursorKey = 'sync_cursor',
  });
  final String cursorKey;
  final bool Function(LocalSyncOperation)? canPushOperation;
  final bool Function()? isCurrent;
  final LocalDatabase database;
  final SyncTransport transport;
  bool _running = false;
  // Provider invalidation can create another engine before the old awaited
  // transport settles. Serialize push AND cursor updates by database identity.
  static final _databaseRuns = Expando<Object>('sync_database_run');

  Future<SyncRunResult> runOnce({
    int batchSize = 50,
    String? operationId,
  }) async {
    if (batchSize < 1 || batchSize > 500) {
      throw RangeError.range(batchSize, 1, 500, 'batchSize');
    }
    if (!(isCurrent?.call() ?? true) ||
        _databaseRuns[database] != null ||
        _running ||
        database.isClosed ||
        database.isMaintenanceActive ||
        database.requiresRestoreReview) {
      return const SyncRunResult(pushed: 0, pulled: 0, conflicts: 0, failed: 0);
    }
    final fence = database.networkFenceToken;
    bool current() =>
        (isCurrent?.call() ?? true) &&
        !database.isClosed &&
        identical(fence, database.networkFenceToken) &&
        !database.isMaintenanceActive &&
        !database.requiresRestoreReview;
    final runToken = Object();
    _databaseRuns[database] = runToken;
    _running = true;
    var pushed = 0;
    var pulled = 0;
    var conflicts = 0;
    var failed = 0;
    var pullAcknowledged = false;
    try {
      final deviceId = database.deviceId();
      for (final operation
          in (operationId == null
              ? database.pendingSyncOperations(
                  limit: batchSize,
                  excludedEntityType: 'assistant_message',
                )
              : database.pendingCommerceOperation(operationId))) {
        if (!current()) break;
        // Preserve legacy conversation rows verbatim, but never treat reconnect
        // or a retry timer as fresh consent to share their text.
        if (operation.entityType == 'assistant_message') continue;
        if (canPushOperation?.call(operation) == false) continue;
        if (database.holdUnprovenSyncOperation(operation.id)) {
          conflicts++;
          continue;
        }
        if (operation.entityType == 'address') {
          if (!database.claimAddressSyncSend(operation.id)) continue;
        } else if (operation.entityType == 'cart_line' ||
            operation.entityType == 'order') {
          if (!database.claimCommerceSyncSend(operation.id)) continue;
        } else {
          if (!database.claimGenericSyncSend(operation.id)) continue;
        }
        final sendAttempts =
            (database.syncOperation(operation.id)?['attempts'] as num?)
                ?.toInt() ??
            (operation.attempts + 1);
        try {
          final result = await transport.push(
            deviceId: deviceId,
            operation: operation,
          );
          if (!current()) {
            _returnInterruptedPush(operation.id, fence);
            break;
          }
          if (result.status == SyncOperationStatus.applied) {
            final remote = result.remote;
            if (remote != null &&
                (remote.entityType != operation.entityType ||
                    remote.entityId != operation.entityId ||
                    remote.version < 0 ||
                    remote.version > 9007199254740991)) {
              database.transaction(() {
                database.recordSyncConflict(
                  conflictId: 'ack:${operation.id}',
                  operationId: operation.id,
                  entityType: operation.entityType,
                  entityId: operation.entityId,
                  local: jsonDecode(operation.payloadJson),
                  remote: const {
                    'review_required': true,
                    'reason': 'acknowledgement_scope_mismatch',
                  },
                  reason: 'acknowledgement_scope_mismatch',
                );
                database.markSyncResult(
                  operation.id,
                  status: SyncOperationStatus.conflict,
                  error: 'acknowledgement_scope_mismatch',
                );
              });
              conflicts++;
              continue;
            }
            database.transaction(() {
              database.markSyncResult(
                operation.id,
                status: SyncOperationStatus.applied,
              );
              if (result.remote != null &&
                  !database.hasOutstandingSyncOperation(
                    operation.entityType,
                    operation.entityId,
                  )) {
                final version =
                    (database.entityRecord(
                              operation.entityType,
                              operation.entityId,
                            )?['version']
                            as num?)
                        ?.toInt() ??
                    0;
                if (version <= operation.version) {
                  final payload = jsonDecode(operation.payloadJson) as Map;
                  if (payload['_commerce_command'] is Map) {
                    database.applyCommerceAcknowledgement(
                      operation,
                      result.remote!,
                    );
                  } else {
                    _applyRemote(result.remote!, force: true);
                  }
                }
              }
            });
            pushed++;
          } else if (result.status == SyncOperationStatus.conflict) {
            final remote = result.conflict ?? result.remote;
            database.transaction(() {
              if (remote != null) {
                database.recordSyncConflict(
                  conflictId: '${operation.id}:${remote.version}',
                  operationId: operation.id,
                  entityType: operation.entityType,
                  entityId: operation.entityId,
                  local: jsonDecode(operation.payloadJson),
                  remote: remote.payload,
                  reason: 'push_conflict',
                );
              }
              database.markSyncResult(
                operation.id,
                status: SyncOperationStatus.conflict,
                error: 'Remote version conflicts with local operation',
              );
            });
            conflicts++;
          } else {
            final retryable = result.failureClass == SyncFailureClass.transient;
            database.markSyncRetry(
              operation.id,
              error: result.error ?? 'push_failed',
              failureClass: result.failureClass,
              nextAttemptAtMs: _nextAttempt(sendAttempts, retryable: retryable),
              deadLetter: !retryable || sendAttempts >= 5,
            );
            failed++;
          }
        } catch (error) {
          if (!current()) {
            _returnInterruptedPush(operation.id, fence);
            break;
          }
          database.markSyncRetry(
            operation.id,
            error: error.toString(),
            failureClass: SyncFailureClass.transient,
            nextAttemptAtMs: _nextAttempt(sendAttempts, retryable: true),
            deadLetter: sendAttempts >= 5,
          );
          failed++;
        }
      }
      if (!current()) {
        return SyncRunResult(
          pushed: pushed,
          pulled: pulled,
          conflicts: conflicts,
          failed: failed,
        );
      }
      if (operationId != null) {
        return SyncRunResult(
          pushed: pushed,
          pulled: 0,
          conflicts: conflicts,
          failed: failed,
        );
      }
      try {
        final pulledResult = await transport.pull(
          deviceId: deviceId,
          cursor: database.syncMetadata(cursorKey),
        );
        // Validate after awaiting even with a non-Dio/custom transport.
        if (!current()) {
          return SyncRunResult(
            pushed: pushed,
            pulled: pulled,
            conflicts: conflicts,
            failed: failed,
          );
        }
        // Only acknowledge a pull after local transaction and cursor commit.
        var pagePulled = 0, pageConflicts = 0;
        if (pulledResult.entities.length > 500) {
          throw const FormatException('sync_page_too_large');
        }
        database.transaction(() {
          for (final entity in pulledResult.entities) {
            if (entity.entityType.isEmpty ||
                entity.entityId.isEmpty ||
                entity.entityType == 'unknown' ||
                entity.entityId == 'unknown' ||
                entity.version < 0 ||
                entity.version > 9007199254740991) {
              throw const FormatException('sync_page_entity_invalid');
            }
            if (database.hasOutstandingSyncOperation(
              entity.entityType,
              entity.entityId,
            )) {
              database.recordSyncConflict(
                conflictId:
                    'pull:${entity.entityType}:${entity.entityId}:${entity.version}',
                operationId: 'pull:${entity.entityType}:${entity.entityId}',
                entityType: entity.entityType,
                entityId: entity.entityId,
                local:
                    database.entityRecord(entity.entityType, entity.entityId) ??
                    const {},
                remote: entity.payload,
                reason: 'outstanding_local_operation',
              );
              pageConflicts++;
              continue;
            }
            if (_applyRemote(entity)) pagePulled++;
          }
          if (pulledResult.nextCursor != null) {
            database.setSyncMetadata(cursorKey, pulledResult.nextCursor!);
          }
        });
        pulled += pagePulled;
        pullAcknowledged = true;
        conflicts += pageConflicts;
      } catch (_) {
        // Pull failure is expected while offline; keep the cursor for retry.
        failed++;
      }
      return SyncRunResult(
        pushed: pushed,
        pulled: pulled,
        conflicts: conflicts,
        failed: failed,
        pullAcknowledged: pullAcknowledged,
      );
    } finally {
      if (identical(_databaseRuns[database], runToken)) {
        _databaseRuns[database] = null;
      }
      _running = false;
    }
  }

  void _returnInterruptedPush(String id, Object previousFence) {
    // A narrow, conditional status release: never apply a stale remote payload.
    database.releaseInterruptedSyncSend(id, previousFence);
  }

  int _nextAttempt(int attempts, {required bool retryable}) {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    if (!retryable || attempts <= 1) return now;
    final exponent = attempts.clamp(0, 8);
    final delayMs = (1000 * (1 << exponent)).clamp(1000, 300000);
    return now + delayMs;
  }

  bool _applyRemote(SyncRemoteEntity entity, {bool force = false}) {
    final local = database.entityRecord(entity.entityType, entity.entityId);
    final localVersion = (local?['version'] as num?)?.toInt() ?? -1;
    if (force || entity.version > localVersion || localVersion < 0) {
      database.applyRemoteEntity(
        entityType: entity.entityType,
        entityId: entity.entityId,
        version: entity.version,
        payload: entity.payload,
        deleted: entity.deleted,
      );
      return true;
    }
    return false;
  }
}

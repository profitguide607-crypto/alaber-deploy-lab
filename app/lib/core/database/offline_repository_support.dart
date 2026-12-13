import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart' as crypto;
import 'package:dio/dio.dart';

import '../local_offline/local_first_contract.dart';
import '../local_offline/offline_mutation_contract.dart';
import 'local_database.dart';
import 'local_entity_store.dart';

class OfflineRepositorySupport {
  OfflineRepositorySupport(this.database) : store = LocalEntityStore(database);
  final LocalDatabase database;
  final LocalEntityStore store;
  static const LocalFirstContract localFirstContract = LocalFirstContract();

  bool isOffline(DioException error) =>
      error.response == null || (error.response?.statusCode ?? 0) >= 500;

  /// Returns the local projection immediately and refreshes it in the background.
  /// A missing local projection falls back to the supplied network refresh.
  Future<T> localFirst<T>({
    required Future<T?> Function() readLocal,
    required Future<T> Function() refresh,
  }) async {
    final cached = await readLocal();
    if (cached != null) {
      unawaited(_refreshSafely(refresh));
      return cached;
    }
    return database.guardDeferredWrites(refresh);
  }

  Future<LocalFirstResult<T>> readLocalFirst<T>({
    required Future<LocalReadSnapshot<T>?> Function() readLocal,
    required Future<LocalReadSnapshot<T>> Function() refresh,
    required bool networkAllowed,
    DateTime? now,
  }) => localFirstContract.read<T>(
    readLocal: readLocal,
    refresh: () => database.guardDeferredWrites(refresh),
    networkAllowed: networkAllowed,
    now: now,
  );

  OfflineMutationReceipt queueMutation(OfflineMutationCommand command) {
    final syncEnabled = database.localEntityRegistryRows().any(
      (row) =>
          row['entity_type'] == command.entityType &&
          (row['sync_enabled'] as num?)?.toInt() == 1,
    );
    if (!syncEnabled) {
      throw StateError('Entity type is not enabled for offline sync');
    }

    final scopedEntityId = LocalEntityStore.scopedId(
      command.scope.key,
      command.entityId,
    );
    final requestBody = <String, Object?>{
      'version': 1,
      'scope': command.scope.key,
      'entityType': command.entityType,
      'entityId': scopedEntityId,
      'operation': command.operation,
      'payload': _canonical(command.payload),
    };
    final requestHash = crypto.sha256
        .convert(utf8.encode(jsonEncode(requestBody)))
        .toString();
    final existingOperation = database.syncOperation(command.operationId);
    if (existingOperation != null) {
      if (existingOperation['entity_type'] != command.entityType ||
          existingOperation['entity_id'] != scopedEntityId ||
          existingOperation['operation'] != command.operation ||
          existingOperation['request_hash'] != requestHash) {
        throw StateError('Operation id was reused with a different payload');
      }
      final existingRecord = database.entityRecord(
        command.entityType,
        scopedEntityId,
      );
      return OfflineMutationReceipt(
        entityId: scopedEntityId,
        operationId: command.operationId,
        requestHash: requestHash,
        version:
            database.usesCanonicalSyncVersion(
              command.entityType,
              command.payload,
            )
            ? ((existingRecord?['version'] as num?)?.toInt() ?? 0)
            : (database.pinnedSyncOperationVersion(existingOperation) ??
                  (throw StateError(
                    'sync_operation_version_evidence_required',
                  ))),
      );
    }

    final current = database.entityRecord(command.entityType, scopedEntityId);
    final currentVersion = (current?['version'] as num?)?.toInt() ?? 0;
    final version = command.version ?? currentVersion + 1;
    if (version <= currentVersion) {
      throw StateError(
        'Local mutation version must advance the current version',
      );
    }

    store.putAndQueue(
      type: command.entityType,
      id: command.entityId,
      scope: command.scope.key,
      payload: command.payload,
      operationId: command.operationId,
      operation: command.operation,
      requestHash: requestHash,
      version: version,
    );

    return OfflineMutationReceipt(
      entityId: scopedEntityId,
      operationId: command.operationId,
      requestHash: requestHash,
      version: version,
    );
  }

  Future<void> _refreshSafely<T>(Future<T> Function() refresh) async {
    try {
      await database.guardDeferredWrites(refresh);
    } catch (_) {
      // A background refresh must never replace usable local data with an error.
    }
  }

  String operationId(String prefix) =>
      '$prefix-${DateTime.now().toUtc().microsecondsSinceEpoch}-'
      '${Random.secure().nextInt(0x7fffffff).toRadixString(16)}';

  Map<String, dynamic> pending({
    required String type,
    required String id,
    required String operation,
    required Object payload,
    String? operationId,
  }) {
    final key = operationId ?? this.operationId(operation);
    store.putAndQueue(
      type: type,
      id: id,
      payload: payload,
      operationId: key,
      operation: operation,
      requestHash: '$type:$id:$operation:${jsonEncode(_canonical(payload))}',
    );
    return payload is Map
        ? payload.cast<String, dynamic>()
        : <String, dynamic>{};
  }

  Object? _canonical(Object? value) {
    if (value is Map) {
      final keys = value.keys.map((key) => key.toString()).toList()..sort();
      return <String, Object?>{
        for (final key in keys) key: _canonical(value[key]),
      };
    }
    if (value is Iterable) return value.map(_canonical).toList(growable: false);
    return value;
  }
}

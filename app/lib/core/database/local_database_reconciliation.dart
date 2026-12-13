part of 'local_database.dart';

/// Local inspection does not assert server acceptance and never clears restore quarantine.
extension LocalDatabaseReconciliation on LocalDatabase {
  List<Map<String, Object?>> inspectUncertainOperations({
    required String actor,
    bool allOwners = false,
    String? company,
  }) {
    final result = <Map<String, Object?>>[];
    for (final row in _database.select(
      "SELECT * FROM sync_operations WHERE status<>? ORDER BY created_at_ms",
      [SyncOperationStatus.applied],
    )) {
      String? owner;
      String? protocol;
      String? workspace;
      bool canonical = false;
      try {
        final payload = jsonDecode(row['payload_json'] as String) as Map;
        final raw = payload['_commerce_command'] ?? payload['_address_command'];
        owner =
            (payload['owner_account_id'] ??
                    (raw is Map ? raw['actorId'] : null))
                ?.toString();
        protocol = raw is Map ? raw['protocol']?.toString() : null;
        workspace = (raw is Map ? raw['companyId'] : payload['company_id'])
            ?.toString();
        if (raw is Map &&
            owner == raw['actorId'] &&
            owner == payload['owner_account_id']) {
          final c = Map<String, dynamic>.from(raw);
          if (protocol == AddressOutboxProtocol.name &&
              row['entity_type'] == 'address') {
            canonical =
                row['request_hash'] == c['requestHash'] &&
                row['request_hash'] == AddressOutboxProtocol.fingerprint(c) &&
                payload['id'] == c['id'] &&
                row['operation'] == c['action'];
          } else if ((protocol == CommerceOutboxProtocol.cart &&
                  row['entity_type'] == 'cart_line') ||
              (protocol == CommerceOutboxProtocol.checkout &&
                  row['entity_type'] == 'order')) {
            canonical =
                row['request_hash'] == CommerceOutboxProtocol.fingerprint(c) &&
                workspace != null &&
                workspace.isNotEmpty;
          }
        }
      } catch (_) {
        /* Invalid and legacy envelopes stay held, unchanged. */
      }
      if (!allOwners &&
          (owner != actor || (workspace != null && workspace != company))) {
        continue;
      }
      final unresolved = _database.select(
        'SELECT 1 FROM sync_conflicts WHERE operation_id=? AND resolved_at_ms IS NULL LIMIT 1',
        [row['operation_id']],
      ).isNotEmpty;
      final lease = (row['lease_until_ms'] as num?)?.toInt() ?? 0;
      final retryState =
          (row['status'] == 'failed' &&
              const ['transient', 'auth'].contains(row['failure_class'])) ||
          (row['status'] == 'dead_letter' &&
              row['failure_class'] == 'transient') ||
          (row['status'] == 'sending' &&
              lease > 0 &&
              lease < DateTime.now().toUtc().millisecondsSinceEpoch);
      result.add({
        'id': row['operation_id'],
        'entityType': row['entity_type'],
        'status': row['status'],
        'hash': row['request_hash'],
        'actor': owner,
        'company': workspace,
        'protocol': protocol,
        'attempts': row['attempts'],
        'canonical': canonical,
        'unresolvedConflict': unresolved,
        'canRetry': owner == actor && canonical && !unresolved && retryState,
      });
    }
    return result;
  }

  void recordOperationReview({
    required String actor,
    required String id,
    required String expectedHash,
    required String expectedStatus,
    required String note,
    String? company,
    bool allOwners = false,
    String decision = 'inspection_only',
  }) {
    _assertWriteAllowed();
    if (note.trim().length < 8 || note.length > 1000) {
      throw StateError('review_note_required');
    }
    final rows =
        inspectUncertainOperations(
              actor: actor,
              company: company,
              allOwners: allOwners,
            )
            .where(
              (r) =>
                  r['id'] == id &&
                  r['hash'] == expectedHash &&
                  r['status'] == expectedStatus,
            )
            .toList();
    if (rows.length != 1) {
      throw LocalWriteBlocked('review_operation_changed_or_unauthorized');
    }
    upsertEntityRecord(
      entityType: 'operation_review',
      entityId: AddressOutboxProtocol.newId('review'),
      version: 1,
      payload: {
        'operation_id': id,
        'actor_id': actor,
        'request_hash': expectedHash,
        'observed_status': expectedStatus,
        'company_id': rows.single['company'],
        'note': note.trim(),
        'at': DateTime.now().toUtc().toIso8601String(),
        'decision': decision,
        'automatic_reconnect': false,
      },
    );
  }

  void authorizeCanonicalRetry({
    required String actor,
    required String id,
    required String expectedHash,
    required String expectedStatus,
    required String note,
    String? company,
  }) {
    _assertWriteAllowed();
    if (requiresRestoreReview || isMaintenanceActive) {
      throw StateError('recovery_quarantined');
    }
    transaction(() {
      final rows = inspectUncertainOperations(actor: actor, company: company)
          .where(
            (r) =>
                r['id'] == id &&
                r['hash'] == expectedHash &&
                r['status'] == expectedStatus &&
                r['canRetry'] == true,
          )
          .toList();
      if (rows.length != 1) {
        throw StateError('recovery_manual_evidence_required');
      }
      recordOperationReview(
        actor: actor,
        id: id,
        expectedHash: expectedHash,
        expectedStatus: expectedStatus,
        note: note,
        company: company,
        decision: 'retry_same_canonical_command_authorized',
      );
      _database.execute(
        'UPDATE sync_operations SET status=?,failure_class=NULL,last_error=NULL,lease_until_ms=NULL,next_attempt_at_ms=NULL,updated_at_ms=? WHERE operation_id=? AND request_hash=? AND status=?',
        [
          SyncOperationStatus.pending,
          DateTime.now().toUtc().millisecondsSinceEpoch,
          id,
          expectedHash,
          expectedStatus,
        ],
      );
    });
    // Original payload, operation ID, request hash and conflict evidence remain untouched.
  }
}

part of 'guest_authority_bridge.dart';

/// Opaque consent snapshot from a validated server preview, not client-authored
/// phone claims. Its captured session/database/network fence must still be live.
class GuestLinkReview {
  GuestLinkReview._(this._command, this._assertCurrent);
  final Map<String, dynamic> _command;
  final void Function() _assertCurrent;
  int get cartLines => _command['expectedCartLines'] as int;
  int get orderCount => _command['expectedOrderCount'] as int;
}

extension GuestAuthorityLinkCommands on GuestAuthorityBridge {
  /// Persist consent and immutable operation evidence atomically in the SAME
  /// outbox. No network POST here and no change to a local cart/order/user ID.
  Future<String> confirmLink(GuestLinkReview review) => _work(false, (
    scope,
    dio,
    storage,
    current,
  ) async {
    if (!identical(_review, review)) {
      throw StateError('guest_link_review_required');
    }
    review._assertCurrent();
    current();
    final command = review._command;
    GuestLinkProtocol.validate(command);
    if (GuestLinkProtocol.scope(command).storageScope != scope.storageScope ||
        command['actorId'] != ref.read(sessionProvider).asData?.value?.id) {
      throw StateError('guest_link_review_scope_changed');
    }
    final proof = await storage.readGuestBinding(scope);
    current();
    review._assertCurrent();
    if (proof == null || proof.serverGuestId != command['serverGuestId']) {
      throw StateError('guest_link_original_proof_required');
    }
    final db = await ref.read(localDatabaseProvider.future);
    current();
    review._assertCurrent();
    final id = GuestLinkProtocol.entityId(scope, proof.serverGuestId);
    final store = LocalEntityStore(db);
    return db.transaction(() {
      final previous = store.get(GuestLinkProtocol.entity, id);
      if (previous != null) {
        final priorCommand = GuestLinkProtocol.command(previous);
        final operation = previous['operation_id'];
        final row = operation is String ? db.syncOperation(operation) : null;
        if (GuestLinkProtocol.fingerprint(priorCommand) !=
                GuestLinkProtocol.fingerprint(command) ||
            row == null ||
            row['request_hash'] != GuestLinkProtocol.fingerprint(command) ||
            db.pinnedSyncOperationVersion(row) != 1) {
          throw StateError('guest_link_existing_operation_requires_review');
        }
        return operation as String;
      }
      proof.requireUnexpired();
      final operation =
          'guest-link-${List.generate(24, (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';
      store.putAndQueue(
        type: GuestLinkProtocol.entity,
        id: id,
        operationId: operation,
        requestHash: GuestLinkProtocol.fingerprint(command),
        version: 1,
        payload: {
          'operation_id': operation,
          'owner_account_id': command['actorId'],
          'company_id': scope.companyId,
          'warehouse_id': scope.warehouseId,
          '_guest_link_command': command,
          'local_pending': true,
          'server_linked': false,
          'phone_ownership_verified': false,
          'grants_permissions': false,
        },
      );
      return operation;
    });
  });

  /// Read only the current user's operation in the selected issuer/principal/
  /// company/warehouse. An applied outbox status AND the verified ack are needed.
  Map<String, dynamic>? linkProgress() {
    final actor = ref.read(sessionProvider).asData?.value;
    final db = ref.read(localDatabaseProvider).asData?.value;
    final company = ref.read(selectedCompanyProvider);
    final warehouse = ref.read(selectedWarehouseProvider);
    if (actor == null ||
        actor.isGuest ||
        actor.isLocalOnly ||
        db == null ||
        db.isClosed ||
        company == null ||
        warehouse == null) {
      return null;
    }
    try {
      final scope = GuestBindingScope(
        authority: ref.read(networkSettingsProvider).effectiveApiBaseUrl,
        principalId: db.visitorPrincipalId(),
        companyId: company,
        warehouseId: warehouse,
      );
      for (final value in LocalEntityStore(db).list(GuestLinkProtocol.entity)) {
        final c = GuestLinkProtocol.command(value);
        if (c['actorId'] != actor.id ||
            GuestLinkProtocol.scope(c).storageScope != scope.storageScope) {
          continue;
        }
        final operation = value['operation_id'];
        final row = operation is String ? db.syncOperation(operation) : null;
        if (row == null ||
            row['request_hash'] != GuestLinkProtocol.fingerprint(c) ||
            db.pinnedSyncOperationVersion(row) != 1) {
          return null;
        }
        final linked =
            row['status'] == 'applied' &&
            value['server_linked'] == true &&
            value['acknowledged_operation_id'] == operation;
        return {
          'operation_id': operation,
          'status': row['status'],
          'server_linked': linked,
        };
      }
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
    return null;
  }
}

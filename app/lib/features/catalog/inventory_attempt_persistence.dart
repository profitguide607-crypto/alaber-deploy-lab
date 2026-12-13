part of 'inventory_admin_repository.dart';

extension _InventoryAttemptPersistence on InventoryAdminRepository {
  bool _needsInventoryReview(
    OfflineRepositorySupport local,
    String company,
    String warehouse,
  ) => InventoryAttemptBarrier.needsReview(
    company: company,
    warehouse: warehouse,
    attempts: local.store.list(InventoryAttemptBarrier.type),
    movements: local.store.list('inventory_movement'),
    operations: local.database.inventoryUnsettledOperations(),
  );

  /// Gate is inspected again atomically by _inventoryWork before each command.
  /// Loading/error/maintenance never authorizes a new command in the panel.
  Future<bool> needsInventoryReview(String company, String warehouse) {
    final actor = _ref.read(sessionProvider).asData?.value;
    final db = _ref.read(localDatabaseProvider).asData?.value;
    bool current() =>
        actor != null &&
        db != null &&
        actor.isActive &&
        !actor.isGuest &&
        !actor.mustChangePassword &&
        actor.hasPermissionFor(company, 'inventory:write') &&
        _ref.read(selectedCompanyProvider) == company &&
        !_ref.read(sessionProvider).isLoading &&
        !_ref.read(localDatabaseProvider).isLoading &&
        !_ref.read(sessionProvider).hasError &&
        !_ref.read(localDatabaseProvider).hasError &&
        identical(actor, _ref.read(sessionProvider).asData?.value) &&
        identical(db, _ref.read(localDatabaseProvider).asData?.value);
    if (!current()) {
      return Future.error(StateError('inventory_review_context_required'));
    }
    return runRepositoryWork(
      _ref,
      () async => _needsInventoryReview(
        OfflineRepositorySupport(db!),
        company,
        warehouse,
      ),
      isAllowed: current,
    );
  }

  void _writeInventoryBarrier(
    OfflineRepositorySupport local,
    Map<String, dynamic> row,
  ) {
    final id = InventoryAttemptBarrier.recordId(row['company_id'], row['key']);
    local.store.put(type: InventoryAttemptBarrier.type, id: id, payload: row);
    InventoryAttemptBarrier.verifyReadback(
      row,
      local.store.get(InventoryAttemptBarrier.type, id),
    );
  }
}

final inventoryReviewBarrierProvider = FutureProvider.autoDispose
    .family<bool, WarehouseInventoryScope>((ref, scope) {
      ref.watch(sessionProvider);
      ref.watch(localDatabaseProvider);
      return ref
          .watch(inventoryAdminRepositoryProvider)
          .needsInventoryReview(scope.companyId, scope.warehouseId);
    });

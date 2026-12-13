part of 'inventory_admin_repository.dart';

extension InventoryAttemptReview on InventoryAdminRepository {
  /// Local inspection only. No mutations, network, reconciliation or release.
  Future<InventoryReviewSnapshot> reviewInventoryAttempts(
    String company,
    String warehouse,
  ) {
    final actor = _ref.read(sessionProvider).asData?.value;
    final db = _ref.read(localDatabaseProvider).asData?.value;
    bool current() =>
        actor != null &&
        db != null &&
        actor.isActive &&
        !actor.isGuest &&
        !actor.mustChangePassword &&
        company.isNotEmpty &&
        warehouse.isNotEmpty &&
        actor.hasPermissionFor(company, 'inventory:write') &&
        _ref.read(selectedCompanyProvider) == company &&
        !_ref.read(sessionProvider).isLoading &&
        !_ref.read(sessionProvider).hasError &&
        !_ref.read(localDatabaseProvider).isLoading &&
        !_ref.read(localDatabaseProvider).hasError &&
        identical(actor, _ref.read(sessionProvider).asData?.value) &&
        identical(db, _ref.read(localDatabaseProvider).asData?.value);
    if (!current()) {
      return Future.error(StateError('inventory_review_context_required'));
    }
    return runRepositoryWork(_ref, () async {
      if (!current()) throw StateError('inventory_review_context_changed');
      final store = OfflineRepositorySupport(db!).store;
      final snapshot = InventoryReviewSnapshot.project(
        actor: actor!.id,
        company: company,
        warehouse: warehouse,
        attempts: store.list(InventoryAttemptBarrier.type),
        movements: store.list('inventory_movement'),
        operations: db.inventoryUnsettledOperations(),
      );
      if (!current()) throw StateError('inventory_review_context_changed');
      return snapshot;
    }, isAllowed: current);
  }
}

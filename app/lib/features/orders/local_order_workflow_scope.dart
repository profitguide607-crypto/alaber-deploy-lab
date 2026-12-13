part of 'local_order_workflow.dart';

class LocalOrderWorkflow extends _LocalOrderWorkflowImplementation {
  LocalOrderWorkflow(super.ref);
  static const nextStates = _LocalOrderWorkflowImplementation.nextStates;
  bool _allowed(
    String permission, {
    bool screen = false,
    bool requireLocal = true,
  }) {
    try {
      final session = ref.read(sessionProvider).asData?.value;
      final db = ref.read(localDatabaseProvider).asData?.value;
      final company = ref.read(selectedCompanyProvider);
      if (session == null ||
          db == null ||
          company == null ||
          session.isGuest ||
          !session.isActive ||
          session.mustChangePassword) {
        return false;
      }
      final store = LocalEntityStore(db),
          saved = session.isLocalOnly
              ? LocalEntityStore(db).get('session_user', session.id)
              : null;
      if (session.isLocalOnly && saved == null) return false;
      final actor = saved == null ? session : SessionUser.fromJson(saved);
      final row = store.get('company', company);
      if (requireLocal &&
          row?['local_only'] != true &&
          row?['local_only'] != 1) {
        return false;
      }
      return actor.isActive &&
          !actor.mustChangePassword &&
          ((screen && actor.isWorkspaceOwner) ||
              actor.hasPermissionFor(company, permission));
    } catch (_) {
      return false;
    }
  }

  Future<T> _work<T>(
    String p,
    Future<T> Function() action, {
    bool screen = false,
  }) => runRepositoryWork(
    ref,
    action,
    isAllowed: () => _allowed(p, screen: screen),
  );
  @override
  Future<void> updateRouting(
    String id, {
    String? collectorRole,
    String? driverRole,
    String? cashRole,
  }) async {
    const permission = 'screen:order-management';
    // Report the unavailable contract to an authorized caller without invoking
    // or relaxing the local-only write guard.
    if (_allowed(permission, screen: true, requireLocal: false) &&
        !_allowed(permission, screen: true)) {
      throw StateError('routing_online_contract_pending');
    }
    await _work(
      permission,
      () => super.updateRouting(
        id,
        collectorRole: collectorRole,
        driverRole: driverRole,
        cashRole: cashRole,
      ),
      screen: true,
    );
  }

  @override
  Future<void> setInvoiceHold(
    String id, {
    required bool hold,
    String reason = '',
  }) => _work(
    'screen:order-management',
    () => super.setInvoiceHold(id, hold: hold, reason: reason),
    screen: true,
  );
  @override
  Future<Map<String, dynamic>> collect({
    required String id,
    required int amount,
    required String destinationType,
    required String destinationId,
    required String operationId,
  }) => _work(
    'payments:write',
    () => super.collect(
      id: id,
      amount: amount,
      destinationType: destinationType,
      destinationId: destinationId,
      operationId: operationId,
    ),
  );
  @override
  Future<void> editQuantity(String id, int index, int quantity) =>
      _work('orders:write', () => super.editQuantity(id, index, quantity));
  @override
  Future<Map<String, dynamic>> transition(String id, String next) => _work(
    next == 'approved' || next == 'rejected'
        ? 'screen:approvals'
        : 'screen:order-management',
    () => super.transition(id, next),
    screen: true,
  );
}

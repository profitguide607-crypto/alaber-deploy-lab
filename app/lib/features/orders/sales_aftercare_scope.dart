part of 'sales_aftercare.dart';

class SalesAftercare extends _SalesAftercareImplementation {
  SalesAftercare(super.ref);
  bool _allowed(String permission) {
    try {
      final db = ref.read(localDatabaseProvider).asData?.value;
      final user = ref.read(sessionProvider).asData?.value;
      final company = ref.read(selectedCompanyProvider);
      if (db == null ||
          user == null ||
          company == null ||
          !user.isActive ||
          user.mustChangePassword ||
          user.isGuest) {
        return false;
      }
      final saved = user.isLocalOnly
          ? LocalEntityStore(db).get('session_user', user.id)
          : null;
      if (user.isLocalOnly && saved == null) return false;
      final actor = saved == null ? user : SessionUser.fromJson(saved);
      final row = LocalEntityStore(db).get('company', company);
      return actor.isActive &&
          !actor.mustChangePassword &&
          actor.hasPermissionFor(company, permission) &&
          (row?['local_only'] == true || row?['local_only'] == 1);
    } catch (_) {
      return false;
    }
  }

  Future<T> _work<T>(String p, Future<T> Function() action) =>
      runRepositoryWork(ref, action, isAllowed: () => _allowed(p));
  @override
  Future<Map<String, dynamic>> custody(
    String orderId, {
    required String guarantorRole,
    bool override = false,
    String reason = '',
  }) => _work(
    'accounting:write',
    () => super.custody(
      orderId,
      guarantorRole: guarantorRole,
      override: override,
      reason: reason,
    ),
  );
  @override
  Future<void> setDelayHours(int hours) =>
      _work('companies:manage', () => super.setDelayHours(hours));
  @override
  Future<Map<String, dynamic>> requestReturn(
    String orderId, {
    required String operationId,
    required Map<String, int> quantities,
    required String reason,
    bool refundDelivery = false,
  }) {
    final copied = Map<String, int>.unmodifiable(quantities);
    return _work(
      'orders:write',
      () => super.requestReturn(
        orderId,
        operationId: operationId,
        quantities: copied,
        reason: reason,
        refundDelivery: refundDelivery,
      ),
    );
  }

  @override
  Future<Map<String, dynamic>> inspectReturn(
    String returnId, {
    required String warehouseId,
    required Map<String, String> conditions,
    required String note,
  }) {
    final copy = Map<String, String>.unmodifiable(conditions);
    return _work(
      'inventory:write',
      () => super.inspectReturn(
        returnId,
        warehouseId: warehouseId,
        conditions: copy,
        note: note,
      ),
    );
  }

  @override
  Future<Map<String, dynamic>> receiveReturn(
    String returnId, {
    required String warehouseId,
  }) => _work(
    'inventory:write',
    () => super.receiveReturn(returnId, warehouseId: warehouseId),
  );
}

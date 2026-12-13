import '../../core/database/repository_write_scope.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../auth/auth_repository.dart';
import '../accounting/local_sales_accounting.dart';

/// Local workflow boundary. The server SalesService.returnInvoice remains the
/// authoritative online path; local invoice identifiers must never be sent to it.
part 'sales_aftercare_scope.dart';

class _SalesAftercareImplementation {
  _SalesAftercareImplementation(this.ref);
  final Ref ref;
  Future<(LocalEntityStore, String, SessionUser)> _access(
    String permission,
  ) async {
    final db = await ref.read(localDatabaseProvider.future);
    final store = LocalEntityStore(db);
    var user = ref.read(sessionProvider).asData?.value;
    if (user != null && user.isLocalOnly && !user.isGuest) {
      final saved = store.get('session_user', user.id);
      if (saved == null) throw StateError('permission_denied');
      user = SessionUser.fromJson(saved);
    }
    final company = ref.read(selectedCompanyProvider);
    if (user == null ||
        company == null ||
        user.isGuest ||
        !user.isActive ||
        user.mustChangePassword ||
        !user.hasPermissionFor(company, permission)) {
      throw StateError('permission_denied');
    }
    final row = store.get('company', company);
    if (row?['local_only'] != true && row?['local_only'] != 1) {
      throw StateError('online_aftercare_requires_server_contract');
    }
    return (store, company, user);
  }

  Future<Map<String, dynamic>> custody(
    String orderId, {
    required String guarantorRole,
    bool override = false,
    String reason = '',
  }) async {
    final (store, company, user) = await _access('accounting:write');
    if (override && !user.hasPermissionFor(company, 'companies:manage')) {
      throw StateError('permission_denied');
    }
    return LocalSalesAccounting(store).assumeCodCustody(
      company: company,
      orderId: orderId,
      guarantorRole: guarantorRole,
      actor: user.id,
      managementOverride: override,
      reason: reason,
    );
  }

  Future<void> setDelayHours(int hours) async {
    final (store, company, _) = await _access('companies:manage');
    if (hours < 0 || hours > 720) throw StateError('cod_policy_invalid');
    final row = store.get('company', company)!;
    store.put(
      type: 'company',
      id: company,
      payload: {...row, 'cod_delay_hours': hours},
    );
  }

  Future<Map<String, dynamic>> requestReturn(
    String orderId, {
    required String operationId,
    required Map<String, int> quantities,
    required String reason,
    bool refundDelivery = false,
  }) async {
    final (store, company, user) = await _access('orders:write');
    return LocalSalesAccounting(store).requestSalesReturn(
      company: company,
      orderId: orderId,
      operationId: operationId,
      quantities: quantities,
      reason: reason,
      actor: user.id,
      refundDelivery: refundDelivery,
    );
  }

  Future<Map<String, dynamic>> inspectReturn(
    String returnId, {
    required String warehouseId,
    required Map<String, String> conditions,
    required String note,
  }) async {
    final (store, company, user) = await _access('inventory:write');
    return LocalSalesAccounting(store).inspectSalesReturn(
      company: company,
      returnId: returnId,
      warehouseId: warehouseId,
      conditions: conditions,
      note: note,
      actor: user.id,
    );
  }

  Future<Map<String, dynamic>> receiveReturn(
    String returnId, {
    required String warehouseId,
  }) async {
    final (store, company, user) = await _access('inventory:write');
    return LocalSalesAccounting(store).receiveSalesReturn(
      company: company,
      returnId: returnId,
      warehouseId: warehouseId,
      actor: user.id,
    );
  }

  Future<Map<String, dynamic>> refund(
    String orderId, {
    required String operationId,
    required String destinationRole,
    required int amount,
  }) async {
    final (store, company, user) = await _access('payments:write');
    return LocalSalesAccounting(store).refundCustomerCredit(
      company: company,
      orderId: orderId,
      operationId: operationId,
      destinationRole: destinationRole,
      amount: amount,
      actor: user.id,
    );
  }
}

final salesAftercareProvider = Provider(SalesAftercare.new);

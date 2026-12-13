import '../../core/database/repository_write_scope.dart';
import '../accounting/local_sales_tax.dart';
import '../auth/auth_repository.dart';
import 'order_local_persistence.dart';
import 'order_routing.dart';
import '../accounting/local_sales_accounting.dart';
import '../payments/local_transfer_guard.dart';
import '../catalog/engine/catalog_stock.dart';
import '../cart/local_checkout_product_guard.dart';
import '../notifications/management_oversight.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';

/// Status changes share the existing scoped order; never create a second order
/// under an unscoped id. Local-only is a storage mode, NOT an admin permission.
part 'local_order_workflow_scope.dart';
part 'local_order_discount.dart';
part 'local_order_workflow_oversight.dart';

class _LocalOrderWorkflowImplementation {
  _LocalOrderWorkflowImplementation(this.ref);
  final Ref ref;
  static const nextStates = <String, Set<String>>{
    'pending_approval': {'approved', 'rejected', 'cancelled'},
    'approved': {'preparing', 'cancelled'},
    'preparing': {'shipped', 'cancelled'},
    'shipped': {'delivered'},
  };

  Future<void> updateRouting(
    String id, {
    String? collectorRole,
    String? driverRole,
    String? cashRole,
  }) async {
    final (store, company, user) = await _routingAccess();
    OrderRouting.assign(
      store,
      company,
      id,
      collectorRole: collectorRole,
      driverRole: driverRole,
      cashRole: cashRole,
      actor: user.id,
    );
  }

  Future<void> setInvoiceHold(
    String id, {
    required bool hold,
    String reason = '',
  }) async {
    final (store, company, user) = await _routingAccess();
    OrderRouting.hold(
      store,
      company,
      id,
      hold: hold,
      reason: reason,
      actor: user.id,
    );
  }

  Future<(LocalEntityStore, String, SessionUser)> _routingAccess() async {
    final db = await ref.read(localDatabaseProvider.future);
    final store = LocalEntityStore(db);
    var user = ref.read(sessionProvider).asData?.value;
    if (user != null && user.isLocalOnly && !user.isGuest) {
      final row = store.get('session_user', user.id);
      if (row == null) throw StateError('permission_denied');
      user = SessionUser.fromJson(row);
    }
    final company = ref.read(selectedCompanyProvider);
    if (company == null ||
        user == null ||
        !user.isActive ||
        user.isGuest ||
        (!user.isWorkspaceOwner &&
            !user.hasPermissionFor(company, 'screen:order-management'))) {
      throw StateError('permission_denied');
    }
    final companyRow = store.get('company', company);
    if (companyRow?['local_only'] != true && companyRow?['local_only'] != 1) {
      throw StateError('routing_online_contract_pending');
    }
    return (store, company, user);
  }

  Future<Map<String, dynamic>> collect({
    required String id,
    required int amount,
    required String destinationType,
    required String destinationId,
    required String operationId,
  }) async {
    final db = await ref.read(localDatabaseProvider.future);
    final store = LocalEntityStore(db);
    var user = ref.read(sessionProvider).asData?.value;
    if (user != null && user.isLocalOnly && !user.isGuest) {
      final row = store.get('session_user', user.id);
      if (row == null) throw StateError('permission_denied');
      user = SessionUser.fromJson(row);
    }
    final company = ref.read(selectedCompanyProvider);
    if (user == null ||
        !user.isActive ||
        user.isGuest ||
        company == null ||
        !user.hasPermissionFor(company, 'payments:write')) {
      throw StateError('permission_denied');
    }
    final records = db
        .entityRecords('order')
        .where((r) => r['deleted'] != 1)
        .where((r) {
          final row = store.get('order', '${r['entity_id']}');
          return row?['id'] == id && row?['company_id'] == company;
        })
        .toList();
    if (records.length != 1) throw StateError('order_not_found');
    final order = store.get('order', '${records.single['entity_id']}')!;
    if (!{
      'approved',
      'preparing',
      'shipped',
      'delivered',
    }.contains(order['status'])) {
      throw StateError('invoice_required');
    }
    final pending = store
        .list('payment_proof')
        .where(
          (p) =>
              p['company_id'] == company &&
              p['invoice_id'] == id &&
              p['status'] == 'pending',
        );
    if (pending.any((p) => operationId != 'proof:${p['id']}')) {
      throw StateError('payment_review_required');
    }
    if (order['invoice_hold'] == true ||
        LocalSalesAccounting(store).invoice(company, id)?['invoice_hold'] ==
            true) {
      throw StateError('invoice_on_hold');
    }
    final actor = user.id;
    final actorUser = user;
    return db.transaction(() {
      final receipt = LocalSalesAccounting(store).collect(
        company: company,
        orderId: id,
        destinationId: destinationId,
        destinationType: destinationType,
        amount: amount,
        operationId: operationId,
        actor: actor,
      );
      final invoice = LocalSalesAccounting(store).invoice(company, id)!;
      saveWorkflowOrder(
        store,
        type: 'order',
        id: id,
        scope: LocalEntityStore.scopeOfId('${records.single['entity_id']}'),
        operation: 'update',
        operationId: 'receipt:$company:$operationId',
        requestHash: 'receipt:$company:$id:$amount:$operationId',
        payload: {
          ...order,
          'paid_minor': invoice['paid_minor'],
          'balance_minor': invoice['balance_minor'],
          'payment_status': invoice['payment_status'],
          'sync_action': 'local_collection',
        },
      );
      store.put(
        type: 'audit_event',
        id: 'receipt:$company:$operationId',
        payload: receipt,
      );
      final recipient = order['owner_account_id'];
      if (recipient != null) {
        store.put(
          type: 'notification',
          id: '$company:receipt:$operationId',
          payload: {
            'id': 'receipt:$operationId',
            'company_id': company,
            '_company': company,
            'recipient_id': recipient,
            'title_ar': 'تأكيد التحصيل',
            'title_en': 'Payment received',
            'body_ar': 'تم تسجيل دفعة لطلبك',
            'body_en': 'A payment was recorded for your order',
            'status': 'unread',
            'type': 'payment',
            'created_at': receipt['created_at'],
            'action_path': '/orders/${Uri.encodeComponent(id)}',
          },
        );
      }
      notifyOversightPayment(
        store, company, id, amount, actorUser, order: order,
      );
      return receipt;
    });
  }

  Future<void> editQuantity(String id, int index, int quantity) async {
    final db = await ref.read(localDatabaseProvider.future);
    final store = LocalEntityStore(db);
    var user = ref.read(sessionProvider).asData?.value;
    if (user != null && user.isLocalOnly && !user.isGuest) {
      final row = store.get('session_user', user.id);
      if (row == null) throw StateError('permission_denied');
      user = SessionUser.fromJson(row);
    }
    final company = ref.read(selectedCompanyProvider);
    if (user == null ||
        user.isGuest ||
        !user.isActive ||
        company == null ||
        !user.hasPermissionFor(company, 'orders:write')) {
      throw StateError('permission_denied');
    }
    final records = db
        .entityRecords('order')
        .where((r) => r['deleted'] != 1)
        .where((r) {
          final row = store.get('order', '${r['entity_id']}');
          return row?['id'] == id && row?['company_id'] == company;
        })
        .toList();
    if (records.length != 1) throw StateError('order_not_found');
    final order = store.get('order', '${records.single['entity_id']}')!;
    if (order['status'] != 'pending_approval' ||
        LocalSalesAccounting(store).invoice(company, id) != null) {
      throw StateError('order_locked');
    }
    if (store
        .list('payment_proof')
        .any(
          (p) =>
              p['company_id'] == company &&
              p['invoice_id'] == id &&
              p['status'] == 'pending',
        )) {
      throw StateError('payment_pending_review_locks_order');
    }
    final lines = (order['items'] as List)
        .whereType<Map>()
        .map((r) => Map<String, dynamic>.from(r))
        .toList();
    if (index < 0 ||
        index >= lines.length ||
        quantity < 0 ||
        quantity > 100000) {
      throw StateError('quantity_invalid');
    }
    if (quantity == 0) {
      if (lines.length == 1) throw StateError('last_order_line');
      lines.removeAt(index);
    } else {
      lines[index]['quantity'] = quantity;
    }
    final book = StockBook(store);
    for (final line in lines) {
      final productId = '${line['variantId'] ?? line['variant_id']}';
      LocalCheckoutProductGuard.validate(
        line: line,
        product: store.get('product', productId),
        company: company,
        warehouse: '${order['warehouse_id']}',
        currency: '${order['currency']}',
        comparePrice: false,
        available: book.sellableQuantity(
          companyId: company,
          warehouseId: '${order['warehouse_id']}',
          productId: productId,
          exceptOrder: id,
        ),
      );
    }
    final subtotal = lines.fold<int>(
      0,
      (sum, row) =>
          sum + (row['quantity'] as int) * (row['unit_price_minor'] as int),
    );
    final now = DateTime.now().toUtc().microsecondsSinceEpoch;
    final oldTax = LocalSalesTax.snapshot(order);
    final revisedTax = oldTax == null
        ? null
        : LocalSalesTax(store).quote(
            company: company,
            warehouse: '${order['warehouse_id']}',
            currency: '${order['currency']}',
            items: lines,
            delivery: order['delivery_fee_minor'] as int? ?? 0,
            discount: oldTax['discount_minor'] as int,
            frozen: oldTax,
          );
    db.transaction(() {
      saveWorkflowOrder(
        store,
        type: 'order',
        id: id,
        scope: LocalEntityStore.scopeOfId('${records.single['entity_id']}'),
        operationId: 'order-edit:$id:$now',
        requestHash: 'order-edit:$id:$index:$quantity:$now',
        operation: 'update',
        payload: {
          ...order,
          'items': lines,
          'subtotal_minor': subtotal,
          'total_minor':
              revisedTax?['total_minor'] ??
              subtotal + (order['delivery_fee_minor'] as int? ?? 0),
          if (revisedTax != null) ...{
            'local_tax_snapshot': revisedTax,
            'tax_minor': revisedTax['tax_minor'],
            'discount_minor': revisedTax['discount_minor'],
          },
          'sync_action': 'order_edit',
        },
      );
      store.put(
        type: 'audit_event',
        id: 'order-edit:$id:$now',
        payload: {
          'actor_id': user!.id,
          'company_id': company,
          'entity_id': id,
          'action': 'order_lines_changed',
          'line': index,
          'quantity': quantity,
          'at': DateTime.now().toUtc().toIso8601String(),
        },
      );
    });
  }

  Future<Map<String, dynamic>> transition(String id, String next) async {
    var user = ref.read(sessionProvider).asData?.value;
    final db = await ref.read(localDatabaseProvider.future);
    final store = LocalEntityStore(db);
    if (user != null && user.isLocalOnly && !user.isGuest) {
      final saved = store.get('session_user', user.id);
      if (saved == null) throw StateError('permission_denied');
      user = SessionUser.fromJson(saved);
    }
    final company = ref.read(selectedCompanyProvider);
    if (user == null || !user.isActive || user.isGuest || company == null) {
      throw StateError('permission_denied');
    }
    if (!user.isWorkspaceOwner &&
        !user.hasPermissionFor(
          company,
          next == 'approved' || next == 'rejected'
              ? 'screen:approvals'
              : 'screen:order-management',
        )) {
      throw StateError('permission_denied');
    }
    Map<String, dynamic>? order;
    String? scope;
    for (final record in db.entityRecords('order')) {
      if (record['deleted'] == 1) continue;
      final row = store.get('order', record['entity_id'].toString());
      if (row?['id'] != id || row?['company_id'] != company) continue;
      if (order != null) throw StateError('duplicate_order_requires_review');
      order = row;
      scope = LocalEntityStore.scopeOfId(record['entity_id'].toString());
    }
    if (order == null) throw StateError('order_not_found');
    if ((order['invoice_hold'] == true ||
            LocalSalesAccounting(store).invoice(company, id)?['invoice_hold'] ==
                true) &&
        {'shipped', 'cancelled'}.contains(next)) {
      throw StateError('invoice_on_hold');
    }
    if (next == 'delivered' && order['recognition_policy'] == 'on_receipt_v1') {
      throw StateError('customer_receipt_required');
    }
    final previous = order['status'].toString();
    if (previous == next) return order; // A retry never repeats side effects.
    if (!(nextStates[previous]?.contains(next) ?? false)) {
      throw StateError('invalid_order_transition');
    }
    final now = DateTime.now().toUtc();
    final history = [
      ...(order['approval_history'] as List? ?? []),
      {
        'actor_id': user.id,
        'from': previous,
        'to': next,
        'at': now.toIso8601String(),
      },
    ];
    final updated = {
      ...order,
      'status': next,
      'approval_history': history,
      'updated_at': now.toIso8601String(),
      'sync_action': 'order_status',
      'orderId': id,
      'companyId': company,
    };
    db.transaction(() {
      final accounting = LocalSalesAccounting(store);
      if ({'approved', 'preparing', 'shipped'}.contains(next)) {
        LocalTransferGuard.assertVerified(store, order!);
      }
      if (next == 'approved') {
        final invoice = accounting.issue(order!);
        updated['sales_invoice_id'] = id;
        updated['invoice_status'] = 'issued';
        updated['paid_minor'] = invoice['paid_minor'];
        updated['balance_minor'] = invoice['balance_minor'];
        updated['payment_status'] =
            invoice['payment_status'] ??
            (invoice['balance_minor'] == 0 ? 'paid' : 'unpaid');
        updated['invoice_number'] = order['order_number'];
      }
      if (next == 'shipped') accounting.ship(order!);
      if (next == 'cancelled' || next == 'rejected') accounting.cancel(order!);
      final companyRow = store.get('company', company);
      if (companyRow?['local_only'] == true || companyRow?['local_only'] == 1) {
        store.put(type: 'order', id: id, scope: scope, payload: updated);
      } else {
        saveWorkflowOrder(
          store,
          type: 'order',
          id: id,
          scope: scope,
          payload: updated,
          operationId: 'order-status:$id:${now.microsecondsSinceEpoch}',
          requestHash: 'order-status:$id:$previous:$next',
          operation: 'update',
        );
      }
      store.put(
        type: 'audit_event',
        id: 'order:$id:${now.microsecondsSinceEpoch}',
        payload: {
          'actor_id': user!.id,
          'company_id': company,
          'entity_id': id,
          'action': 'order_status',
          'from': previous,
          'to': next,
          'at': now.toIso8601String(),
        },
      );
      final recipient = order!['owner_account_id'];
      if (recipient != null) {
        final notificationId = 'order:$id:${now.microsecondsSinceEpoch}';
        store.put(
          type: 'notification',
          id: '$company:$notificationId',
          payload: {
            'id': notificationId,
            '_company': company,
            'company_id': company,
            'recipient_id': recipient,
            'type': 'order_status',
            'entity_type': 'order',
            'entity_id': id,
            'title_ar': 'تحديث الطلب',
            'title_en': 'Order update',
            'body_ar': 'تغيرت حالة طلبك',
            'body_en': 'Your order status changed',
            'action_path': '/orders/${Uri.encodeComponent(id)}',
            'status': 'unread',
            'created_at': now.toIso8601String(),
          },
        );
      }
      notifyOversightStage(
        store, company, id, next, user, order: order,
      );
    });
    return updated;
  }
}

final localOrderWorkflowProvider = Provider<LocalOrderWorkflow>(
  LocalOrderWorkflow.new,
);

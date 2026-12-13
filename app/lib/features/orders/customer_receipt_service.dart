import 'order_local_persistence.dart';
import '../shipping/carrier_commission.dart';
import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../accounting/local_sales_accounting.dart';
import '../auth/auth_repository.dart';
import 'customer_receipt_payment_state.dart';
import 'customer_return_policy.dart';

/// Customer acknowledgement is separate from staff dispatch status. It cannot
/// assert a payment: paid is derived exclusively from recorded invoice receipts.
class CustomerReceiptService {
  CustomerReceiptService(this.store);
  final LocalEntityStore store;

  Map<String, dynamic> confirm({
    required String company,
    required String orderId,
    required String scope,
    required SessionUser actor,
    required String mode,
    String undertaking = '',
  }) {
    final saved = actor.isLocalOnly && !actor.isGuest
        ? store.get('session_user', actor.id)
        : null;
    if (actor.isLocalOnly && !actor.isGuest && saved == null) {
      throw StateError('permission_denied');
    }
    if (saved != null) actor = SessionUser.fromJson(saved);
    final order = store.getScoped('order', scope, orderId);
    if (order == null || order['company_id'] != company) {
      throw StateError('order_not_found');
    }
    final own = order['owner_account_id'] == actor.id;
    if (!actor.isActive || actor.mustChangePassword || !own) {
      throw StateError('permission_denied');
    }
    final localCompany = store.get('company', company);
    if (localCompany?['local_only'] != true &&
        localCompany?['local_only'] != 1) {
      throw StateError('receipt_server_contract_pending');
    }
    if (store.get('failed_delivery_closure', '$company:$orderId') != null) {
      throw StateError('failed_delivery_closed');
    }
    final old = store.get('customer_receipt', '$company:$orderId');
    if (old != null) {
      if (old['mode'] != mode || old['undertaking'] != undertaking.trim()) {
        throw StateError('idempotency_conflict');
      }
      return old;
    }
    if (order['status'] != 'shipped') throw StateError('order_not_shipped');
    final accounting = LocalSalesAccounting(store);
    final invoice = accounting.invoice(company, orderId);
    if (invoice == null ||
        invoice['status'] == 'void' ||
        order['invoice_hold'] == true ||
        invoice['invoice_hold'] == true) {
      throw StateError('invoice_unavailable');
    }
    final balance = accounting.number(invoice['balance_minor']);
    if (mode == 'credit') {
      final customer = store.get('customer', '${invoice['customer_id']}');
      if (customer?['company_id'] != company ||
          !CustomerReceiptPaymentState.approvedCredit(customer)) {
        throw StateError('receipt_credit_approval_required');
      }
    }
    if (!{'paid', 'credit'}.contains(mode) ||
        balance < 0 ||
        (mode == 'paid' && balance != 0) ||
        (mode == 'credit' &&
            (balance <= 0 ||
                undertaking.trim().length < 3 ||
                undertaking.trim().length > 500))) {
      throw StateError('receipt_payment_or_undertaking_invalid');
    }
    return store.database.transaction(() {
      accounting.recognizeAtReceipt(order);
      final now = DateTime.now().toUtc().toIso8601String();
      final receipt = <String, dynamic>{
        'id': '$company:$orderId',
        'company_id': company,
        'order_id': orderId,
        'actor_id': actor.id,
        'mode': mode,
        'undertaking': undertaking.trim(),
        'balance_minor': balance,
        'created_at': now,
        'collector_role': order['collector_role'],
        'driver_role': order['driver_role'],
      };
      store.put(
        type: 'customer_receipt',
        id: '$company:$orderId',
        payload: receipt,
      );
      CarrierCommission.accrueAtReceipt(store, company, orderId);
      saveWorkflowOrder(
        store,
        operationId: 'customer-receipt:$company:$orderId',
        requestHash: '$company:$orderId:$mode:${undertaking.trim()}',
        type: 'order',
        id: orderId,
        scope: scope,
        payload: {
          ...order,
          'status': 'delivered',
          'customer_received_at': now,
          'customer_return_policy': customerReturnSnapshot(DateTime.parse(now)),
          'order_session_closed_at': now,
          'receipt_mode': mode,
          'paid_minor': invoice['paid_minor'],
          'balance_minor': balance,
          'approval_history': [
            ...(order['approval_history'] as List? ?? []),
            {
              'from': 'shipped',
              'to': 'delivered',
              'actor_id': actor.id,
              'at': now,
            },
          ],
        },
      );
      store.put(
        type: 'audit_event',
        id: 'customer-receipt:$company:$orderId',
        payload: {...receipt, 'action': 'customer_receipt_confirmed'},
      );
      store.put(
        type: 'notification',
        id: '$company:customer-receipt:$orderId',
        payload: {
          'id': 'customer-receipt:$orderId',
          'company_id': company,
          '_company': company,
          'recipient_id': order['owner_account_id'],
          'type': 'order_status',
          'title_ar': 'تم الاستلام',
          'title_en': 'Order received',
          'body_ar': 'تم تأكيد استلام طلبك',
          'body_en': 'Your order receipt was confirmed',
          'status': 'unread',
          'created_at': now,
          'action_path': '/orders/${Uri.encodeComponent(orderId)}',
        },
      );
      return receipt;
    });
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/session/session_providers.dart';
import '../accounting/local_sales_accounting.dart';
import '../cart/commerce_repository.dart';
import 'customer_receipt_payment_state.dart';

final customerReceiptPaymentProvider =
    FutureProvider.family<CustomerReceiptPaymentState, String>((ref, id) async {
      final actor = ref.watch(sessionProvider).asData?.value;
      final order = await ref.watch(orderDetailProvider(id).future);
      final company = '${order['company_id'] ?? ''}';
      if (actor == null || !actor.isActive || actor.mustChangePassword) {
        throw StateError('permission_denied');
      }
      if (actor.isLocalOnly) {
        final db = await ref.watch(localDatabaseProvider.future);
        final store = LocalEntityStore(db);
        final invoice = LocalSalesAccounting(store).invoice(company, id);
        final customer = store.get('customer', '${order['customer_id']}');
        if (invoice == null ||
            invoice['status'] == 'void' ||
            invoice['invoice_hold'] == true ||
            invoice['owner_account_id'] != actor.id) {
          return const CustomerReceiptPaymentState(
            balance: null,
            creditApproved: false,
          );
        }
        return CustomerReceiptPaymentState.fromSnapshot(
          invoice,
          creditApproved:
              customer?['company_id'] == company &&
              CustomerReceiptPaymentState.approvedCredit(customer),
        );
      }
      final aftercare = order['aftercare'];
      return CustomerReceiptPaymentState.fromSnapshot(
        {
          ...order,
          if (aftercare is Map && aftercare['outstanding_minor'] != null)
            'balance_minor': aftercare['outstanding_minor'],
        },
        creditApproved:
            order['receipt_credit_approved'] == true ||
            order['receipt_credit_approved'] == 1,
      );
    });

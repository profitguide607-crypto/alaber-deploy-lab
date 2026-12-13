import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'customer_membership_repository.dart';
import 'customer_directory_panel.dart';

Future<void> promptMembershipAfterCollection(
  BuildContext context,
  WidgetRef ref, {
  required String companyId,
  required String invoiceOrderReference,
  required Map<String, dynamic> receipt,
}) async {
  final actor = ref.read(sessionProvider).asData?.value;
  if (actor == null ||
      !actor.isLocalOnly ||
      !actor.isActive ||
      actor.mustChangePassword ||
      actor.isGuest ||
      ref.read(selectedCompanyProvider) != companyId ||
      !actor.hasPermissionFor(companyId, 'users:manage') ||
      !actor.hasPermissionFor(companyId, 'screen:customers') ||
      receipt['local_pending'] == true) {
    return;
  }
  final db = ref.read(localDatabaseProvider).asData?.value;
  if (db == null) return;
  final store = LocalEntityStore(db),
      invoice = store
          .list('local_sales_invoice')
          .where(
            (i) =>
                i['company_id'] == companyId &&
                (i['order_id'] == invoiceOrderReference ||
                    i['id'] == invoiceOrderReference),
          )
          .toList();
  if (invoice.length != 1) return;
  final customerId = '${invoice.single['customer_id'] ?? ''}';
  if (customerId.isEmpty ||
      store.getScoped('customer_membership', companyId, customerId) != null) {
    return;
  }
  try {
    final customers = await ref
        .read(customerMembershipRepositoryProvider)
        .list();
    final customer = customers.where((c) => c['id'] == customerId).firstOrNull;
    if (customer == null ||
        !context.mounted ||
        !identical(ref.read(sessionProvider).asData?.value, actor) ||
        ref.read(selectedCompanyProvider) != companyId) {
      return;
    }
    await editCustomerMembership(context, ref, customer);
  } catch (_) {
    /* A membership dialog must never undo or repeat a successful receipt. */
  }
}

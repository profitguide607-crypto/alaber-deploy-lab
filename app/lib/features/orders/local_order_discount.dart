part of 'local_order_workflow.dart';

/// Discounts edit the existing pending order; approved invoices are never repriced.
extension LocalOrderDiscount on LocalOrderWorkflow {
  Future<void> applyDiscount({
    required String id,
    required int amountMinor,
    required String reason,
    required String expectedTaxHash,
    required String operationId,
  }) => _work('accounting:write', () async {
    if (!_allowed('orders:write') ||
        operationId.length < 16 ||
        operationId.length > 128 ||
        reason.trim().length < 5 ||
        reason.length > 500) {
      throw StateError('discount_permission_or_input_invalid');
    }
    LocalSalesTax.money(amountMinor);
    final db = await ref.read(localDatabaseProvider.future);
    final store = LocalEntityStore(db);
    final company = ref.read(selectedCompanyProvider)!;
    final actor = ref.read(sessionProvider).asData!.value!;
    final found = OrderRouting.resolve(store, company, id);
    final order = found.row;
    final auditId = '$company:discount:$operationId';
    final old = store.get('audit_event', auditId);
    if (old != null) {
      if (old['action'] != 'order_discount_changed' ||
          old['company_id'] != company ||
          old['order_id'] != id ||
          old['amount_minor'] != amountMinor ||
          old['reason'] != reason.trim() ||
          old['expected_tax_hash'] != expectedTaxHash) {
        throw StateError('idempotency_conflict');
      }
      return;
    }
    if (order['status'] != 'pending_approval' ||
        LocalSalesAccounting(store).invoice(company, id) != null ||
        store
            .list('payment_proof')
            .any(
              (p) =>
                  p['company_id'] == company &&
                  p['invoice_id'] == id &&
                  p['status'] == 'pending',
            )) {
      throw StateError('order_locked');
    }
    final snapshot = LocalSalesTax.snapshot(order);
    if (snapshot == null || snapshot['hash'] != expectedTaxHash) {
      throw StateError('local_tax_quote_changed_review_required');
    }
    final quote = LocalSalesTax(store).quote(
      company: company,
      warehouse: '${order['warehouse_id']}',
      currency: '${order['currency']}',
      items: (order['items'] as List)
          .map((r) => Map<String, dynamic>.from(r as Map))
          .toList(),
      delivery: LocalSalesTax.money(order['delivery_fee_minor']),
      discount: amountMinor,
      frozen: snapshot,
    );
    if ((quote['total_minor'] as int) <= 0) {
      throw StateError('invoice_amount_invalid');
    }
    db.transaction(() {
      // No outbox: quote() rejects remote companies instead of inventing a cloud policy.
      store.put(
        type: 'order',
        id: found.entityId,
        payload: {
          ...order,
          'local_tax_snapshot': quote,
          'discount_minor': quote['discount_minor'],
          'tax_minor': quote['tax_minor'],
          'total_minor': quote['total_minor'],
        },
      );
      store.put(
        type: 'audit_event',
        id: auditId,
        payload: {
          'company_id': company,
          'order_id': id,
          'actor_id': actor.id,
          'action': 'order_discount_changed',
          'amount_minor': amountMinor,
          'reason': reason.trim(),
          'expected_tax_hash': expectedTaxHash,
          'result_tax_hash': quote['hash'],
          'at': DateTime.now().toUtc().toIso8601String(),
        },
      );
    });
  });
}

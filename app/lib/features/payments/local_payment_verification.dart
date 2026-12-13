part of 'local_payment_service.dart';

extension _LocalPaymentVerification on _LocalPaymentImplementation {
  Map<String, dynamic> _postVerifiedTransfer(
    LocalEntityStore local,
    String company,
    Map<String, dynamic> proof,
    SessionUser actor, {
    required bool verifiedReceived,
    required String receivedReference,
  }) {
    if (!verifiedReceived) {
      throw StateError('payment_actual_receipt_verification_required');
    }
    PaymentProofInput.reference(receivedReference, received: true);
    PaymentProofInput.requireIndependentReviewer(proof, actor.id);
    final method = local.get(
      'payment_method',
      '$company:${proof['method_id']}',
    );
    if (method == null ||
        method['company_id'] != company ||
        method['is_active'] != true ||
        method['currency'] != proof['currency'] ||
        method['destination_type'] != proof['destination_type'] ||
        method['destination_id'] != proof['destination_id'] ||
        !_destinationPublished(local, company, method)) {
      throw StateError('payment_destination_changed');
    }
    final destination = local.get(
      '${method['destination_type']}',
      '$company:${method['destination_id']}',
    );
    PaymentProofInput.details(
      Map<String, dynamic>.from(
        (destination?['customer_display'] as Map?) ?? {},
      ),
      senderAccount: '${proof['sender_account'] ?? ''}',
      attachment: '${proof['attachment_image'] ?? ''}',
    );
    final used = local
        .list('payment_proof')
        .where(
          (p) =>
              p['company_id'] == company &&
              p['id'] != proof['id'] &&
              p['status'] == 'accepted' &&
              p['destination_type'] == proof['destination_type'] &&
              p['destination_id'] == proof['destination_id'] &&
              p['received_reference'] == receivedReference.trim(),
        );
    if (used.isNotEmpty) {
      throw StateError('payment_received_reference_already_used');
    }
    final records = local.database.entityRecords('order').where((r) {
      if (r['deleted'] == 1) return false;
      final o = local.get('order', '${r['entity_id']}');
      return o?['company_id'] == company && o?['id'] == proof['invoice_id'];
    }).toList();
    if (records.length != 1) throw StateError('order_not_found');
    final key = '${records.single['entity_id']}';
    final order = local.get('order', key)!;
    if (!{
          'pending_approval',
          'approved',
          'preparing',
          'shipped',
          'delivered',
        }.contains(order['status']) ||
        order['invoice_hold'] == true ||
        order['currency'] != proof['currency']) {
      throw StateError('payment_order_state_invalid');
    }
    final accounting = LocalSalesAccounting(local),
        id = '${proof['invoice_id']}';
    var invoice = accounting.invoice(company, id);
    if (invoice == null) {
      // New checkout transfers must be verifiable BEFORE approval. Issuing an
      // on-receipt invoice here recognizes no revenue and releases no stock.
      // Legacy orders keep their existing policy and require separate review.
      if (order['status'] != 'pending_approval' ||
          order['recognition_policy'] != 'on_receipt_v1' ||
          proof['amount_minor'] is! int ||
          (proof['amount_minor'] as int) > (order['total_minor'] as int)) {
        throw StateError('payment_preapproval_invoice_requires_review');
      }
      invoice = accounting.issue(order);
    }
    if (invoice['invoice_hold'] == true || invoice['status'] == 'void') {
      throw StateError('invoice_on_hold');
    }
    final oldReceipt = local.get(
      'local_collection',
      '$company:proof:${proof['id']}',
    );
    if (oldReceipt == null &&
        (proof['amount_minor'] is! int ||
            (proof['amount_minor'] as int) <= 0 ||
            (proof['amount_minor'] as int) >
                (invoice['balance_minor'] as int))) {
      throw StateError('payment_outstanding_changed');
    }
    final receipt = accounting.collect(
      company: company,
      orderId: id,
      destinationId: '${proof['destination_id']}',
      destinationType: '${proof['destination_type']}',
      amount: proof['amount_minor'] as int,
      operationId: 'proof:${proof['id']}',
      actor: actor.id,
    );
    final latest = accounting.invoice(company, id)!;
    if ((latest['balance_minor'] as int) < 0) {
      throw StateError('payment_outstanding_invalid');
    }
    local.put(
      type: 'order',
      id: key,
      payload: {
        ...order,
        'sales_invoice_id': id,
        'invoice_status': latest['status'],
        'invoice_number': latest['invoice_number'],
        'paid_minor': latest['paid_minor'],
        'balance_minor': latest['balance_minor'],
        'payment_status': latest['payment_status'],
        'verified_payment_proof_id': proof['id'],
      },
    );
    return receipt;
  }
}

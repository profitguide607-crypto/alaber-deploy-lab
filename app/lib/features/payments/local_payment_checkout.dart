part of 'local_payment_service.dart';

/// Checkout uses the same published methods and payment_proof queue as invoices.
/// A transfer reference is a claim, never evidence of a settled payment.
extension LocalPaymentCheckout on LocalPaymentService {
  Map<String, dynamic> checkoutMethod(
    LocalEntityStore local, {
    required String company,
    required String methodId,
    required String kind,
    required String currency,
    required String reference,
    String senderAccount = '',
    String attachment = '',
  }) {
    final workspace = local.get('company', company);
    if (!(workspace?['local_only'] == true || workspace?['local_only'] == 1)) {
      throw StateError('offline_transfer_requires_server_contract');
    }
    final row = local.get('payment_method', '$company:$methodId');
    final expected = kind == 'bank' ? 'bank_transfer' : 'wallet_transfer';
    if (row == null ||
        row['company_id'] != company ||
        row['is_active'] != true ||
        row['transfer_type'] != expected) {
      throw StateError('payment_method_not_found');
    }
    if (row['currency'] != currency) {
      throw StateError('payment_currency_mismatch');
    }
    PaymentProofInput.reference(reference);
    final destination = local.get(
      '${row['destination_type']}',
      '$company:${row['destination_id']}',
    );
    if (destination == null ||
        (destination['_company'] ?? destination['company_id']) != company ||
        !(destination['is_active'] == true || destination['is_active'] == 1)) {
      throw StateError('payment_destination_invalid');
    }
    final ledger = local.get(
      'ledger_account',
      '${destination['ledger_account_id'] ?? destination['ledgerAccountId']}',
    );
    if (ledger == null ||
        ledger['_company'] != company ||
        !(ledger['is_active'] == true || ledger['is_active'] == 1) ||
        !(ledger['is_posting'] == true || ledger['is_posting'] == 1) ||
        ledger['account_type'] != 'asset') {
      throw StateError('payment_ledger_required');
    }
    if (!_destinationPublished(local, company, row)) {
      throw StateError('payment_currency_mismatch');
    }
    if (local
        .list('payment_proof')
        .any(
          (p) =>
              p['company_id'] == company &&
              p['method_id'] == methodId &&
              p['reference'] == reference.trim() &&
              p['status'] != 'rejected',
        )) {
      throw StateError('payment_duplicate');
    }
    final details = PaymentProofInput.details(
      Map<String, dynamic>.from(
        (destination['customer_display'] as Map?) ?? {},
      ),
      senderAccount: senderAccount,
      attachment: attachment,
    );
    return {...row, '_proof_details': details};
  }

  Map<String, dynamic> recordCheckoutProof(
    LocalEntityStore local, {
    required Map<String, dynamic> order,
    required Map<String, dynamic> method,
    required String reference,
  }) {
    final company = '${order['company_id']}';
    final id = 'checkout-${order['id']}';
    final row = <String, dynamic>{
      'id': id,
      'invoice_id': order['id'],
      'company_id': company,
      'owner_account_id': order['owner_account_id'],
      'customer_id': order['customer_id'],
      'method_id': method['id'],
      'public_label': method['public_label'],
      'reference': PaymentProofInput.reference(reference),
      'amount_minor': order['total_minor'],
      'currency': order['currency'],
      'status': 'pending',
      'destination_type': method['destination_type'],
      'destination_id': method['destination_id'],
      'submitted_at': DateTime.now().toUtc().toIso8601String(),
      'source': 'checkout',
      ...Map<String, dynamic>.from((method['_proof_details'] as Map?) ?? {}),
    };
    local.put(type: 'payment_proof', id: '$company:$id', payload: row);
    local.put(
      type: 'audit_event',
      id: '$company:$id:submitted',
      payload: {
        'company_id': company,
        'entity_id': id,
        'actor_id': order['owner_account_id'],
        'action': 'payment_proof_submitted',
        'at': row['submitted_at'],
      },
    );
    notifyChanged();
    return row;
  }
}

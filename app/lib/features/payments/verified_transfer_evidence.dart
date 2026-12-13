/// Read-only verification of already stored evidence. Never posts a receipt,
/// accepts a proof, changes a balance or upgrades an older verification contract.
abstract final class VerifiedTransferEvidence {
  static int validate({
    required Map<String, dynamic> order,
    required Map<String, dynamic> proof,
    required Map<String, dynamic>? collection,
    required Map<String, dynamic>? voucher,
    required Map<String, dynamic>? journal,
  }) {
    Never reject() =>
        throw StateError('order_payment_evidence_requires_review');
    bool text(Object? value) => value is String && value.trim().isNotEmpty;
    final company = order['company_id'], id = order['id'];
    final owner = order['owner_account_id'], customer = order['customer_id'];
    final proofId = proof['id'], amount = proof['amount_minor'];
    final operation = 'proof:$proofId',
        journalId = 'payment:$company:proof:$proofId';
    final reference = proof['received_reference'];
    final reviewer = proof['reviewed_by'];
    final currency = order['currency'];
    final destinationType =
        {'bank', 'bank_transfer'}.contains(order['payment_method'])
        ? 'bank_account'
        : 'wallet_account';
    if (!text(company) ||
        !text(id) ||
        !text(owner) ||
        !text(customer) ||
        !text(proofId) ||
        !text(currency) ||
        !text(proof['method_id']) ||
        !text(proof['destination_id']) ||
        amount is! int ||
        amount <= 0 ||
        amount > 9007199254740991 ||
        proof['company_id'] != company ||
        proof['invoice_id'] != id ||
        proof['owner_account_id'] != owner ||
        proof['customer_id'] != customer ||
        proof['currency'] != currency ||
        proof['status'] != 'accepted' ||
        proof['destination_type'] != destinationType ||
        proof['verified_received'] != true ||
        proof['verification_contract'] != 'manual_company_statement_v1' ||
        !text(reviewer) ||
        reviewer == owner ||
        reference is! String ||
        reference.trim().length < 3 ||
        reference.trim().length > 160 ||
        (order['payment_method_id'] != null &&
            order['payment_method_id'] != proof['method_id']) ||
        collection == null ||
        voucher == null ||
        journal == null) {
      reject();
    }
    final receiptId = 'invoice:$operation';
    if (proof['receipt_id'] != receiptId ||
        proof['collection_id'] != operation ||
        collection['id'] != operation ||
        collection['actor_id'] != reviewer ||
        collection['receipt_id'] != receiptId ||
        voucher['id'] != receiptId ||
        voucher['source'] != 'invoice' ||
        voucher['invoice_id'] != id ||
        voucher['journal_id'] != journalId ||
        voucher['actor_id'] != reviewer ||
        !text(voucher['destination_account']) ||
        journal['id'] != journalId ||
        journal['company_id'] != company ||
        journal['customer_id'] != customer ||
        journal['currency'] != currency ||
        journal['immutable'] != true ||
        (journal['status'] != null && journal['status'] != 'posted') ||
        journal['total_debit'] != amount ||
        journal['total_credit'] != amount) {
      reject();
    }
    for (final record in [collection, voucher]) {
      if (record['company_id'] != company ||
          record['order_id'] != id ||
          record['customer_id'] != customer ||
          record['amount_minor'] != amount ||
          record['currency'] != currency ||
          record['destination_type'] != destinationType ||
          record['destination_id'] != proof['destination_id']) {
        reject();
      }
    }
    final lines = journal['lines'];
    if (lines is! List || lines.length < 2) reject();
    var debit = BigInt.zero,
        credit = BigInt.zero,
        destinationDebit = BigInt.zero;
    for (final line in lines) {
      if (line is! Map) reject();
      final d = line['debit'], c = line['credit'];
      if (!text(line['account']) ||
          d is! int ||
          c is! int ||
          d < 0 ||
          c < 0 ||
          d > 9007199254740991 ||
          c > 9007199254740991 ||
          (d > 0 && c > 0)) {
        reject();
      }
      debit += BigInt.from(d);
      credit += BigInt.from(c);
      if (line['account'] == voucher['destination_account']) {
        destinationDebit += BigInt.from(d) - BigInt.from(c);
      }
    }
    if (debit != BigInt.from(amount) ||
        credit != debit ||
        destinationDebit != debit) {
      reject();
    }
    return amount;
  }
}

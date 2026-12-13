/// Receipt review contracts only; these pure checks neither post nor infer
/// bank settlement. Fixtures in tests are NOT original financial evidence.
class PaymentReviewExpectation {
  const PaymentReviewExpectation({
    required this.proofId,
    required this.invoiceId,
    required this.customerId,
    required this.amountMinor,
    required this.currency,
    required this.submittedBy,
    required this.method,
    this.methodId = '',
    this.remoteBankId,
    this.remoteWalletId,
    this.destinationType = '',
    this.destinationId = '',
  });
  final String proofId, invoiceId, customerId, currency, submittedBy, method;
  final String destinationType, destinationId;
  final String methodId;
  final String? remoteBankId, remoteWalletId;
  final int amountMinor;
  void validate(
    String proof,
    String actor,
    String decision,
    bool verified,
    String reference,
    String? reason,
  ) {
    if (proofId != proof ||
        ![
          proofId,
          invoiceId,
          customerId,
          submittedBy,
          actor,
        ].every(PaymentReviewAcknowledgement.identity) ||
        submittedBy == actor ||
        amountMinor <= 0 ||
        amountMinor > 9007199254740991 ||
        !RegExp(r'^[A-Z]{3}$').hasMatch(currency) ||
        !{'accepted', 'rejected'}.contains(decision)) {
      throw StateError('payment_review_expectation_invalid');
    }
    if (decision == 'accepted' &&
        (!verified ||
            reference.trim().length < 3 ||
            reference.trim().length > 160 ||
            !{'bank_transfer', 'wallet_transfer'}.contains(method))) {
      throw StateError('payment_manual_statement_required');
    }
    if (decision == 'rejected' &&
        ((reason?.trim().length ?? 0) < 2 ||
            (reason?.trim().length ?? 0) > 500)) {
      throw StateError('payment_rejection_reason_required');
    }
  }
}

class PaymentReviewAcknowledgement {
  const PaymentReviewAcknowledgement._(
    this.proofId,
    this.decision, {
    this.receiptId,
    this.journalId,
    this.receiptNumber,
  });
  final String proofId, decision;
  final String? receiptId, journalId, receiptNumber;
  bool get receiptConfirmed =>
      decision == 'accepted' && receiptId != null && journalId != null;
  static bool identity(Object? v) =>
      v is String && v.isNotEmpty && v == v.trim();
  static Map<String, dynamic> _row(Object? value) {
    if (value is! Map || value.keys.any((v) => v is! String)) {
      throw const FormatException('payment_review_ack_invalid');
    }
    final row = Map<String, dynamic>.from(value);
    for (final flag in [
      'pending',
      'local_pending',
      'requires_online_commit',
      'unposted_local',
    ]) {
      if (row[flag] != null && row[flag] != false && row[flag] != 0) {
        throw const FormatException('payment_review_not_confirmed');
      }
    }
    if (row['posted'] == false) {
      throw const FormatException('payment_review_not_posted');
    }
    return row;
  }

  static void _require(bool value) {
    if (!value) throw const FormatException('payment_review_ack_mismatch');
  }

  static PaymentReviewAcknowledgement remote(
    Object? value,
    String company,
    PaymentReviewExpectation expected,
    String decision,
    String? reason,
  ) {
    final row = _row(value);
    for (final alias in ['companyId', 'company_id', '_company']) {
      _require(row[alias] == null || row[alias] == company);
    }
    _require(
      row['local_only'] == null ||
          row['local_only'] == false ||
          row['local_only'] == 0,
    );
    if (decision == 'rejected') {
      _require(
        row['proofId'] == expected.proofId &&
            row['companyId'] == company &&
            row['status'] == 'rejected' &&
            row['reason'] == reason?.trim(),
      );
      return PaymentReviewAcknowledgement._(expected.proofId, decision);
    }
    _require(
      row['status'] == null ||
          row['status'] == 'posted' ||
          row['status'] == 'accepted',
    );
    for (final pair in {
      'invoiceId': expected.invoiceId,
      'customerId': expected.customerId,
      'amountMinor': expected.amountMinor,
      'proofId': expected.proofId,
    }.entries) {
      _require(row[pair.key] == null || row[pair.key] == pair.value);
    }
    _require(
      decision == 'accepted' &&
          row['company_id'] == company &&
          row['invoice_id'] == expected.invoiceId &&
          row['customer_id'] == expected.customerId &&
          row['amount_minor'] is int &&
          row['amount_minor'] == expected.amountMinor &&
          row['currency'] == expected.currency &&
          row['method'] == expected.method &&
          row['idempotency_key'] == 'payment-proof:${expected.proofId}' &&
          identity(row['id']) &&
          identity(row['receipt_number']) &&
          identity(row['journal_entry_id']),
    );
    final bank = identity(row['bank_account_id']),
        wallet = identity(row['wallet_account_id']);
    _require(bank != wallet);
    // Wallet method may use a bank destination in the retained server contract.
    _require(expected.method != 'bank_transfer' || bank);
    return PaymentReviewAcknowledgement._(
      expected.proofId,
      decision,
      receiptId: row['id'],
      journalId: row['journal_entry_id'],
      receiptNumber: row['receipt_number'],
    );
  }

  static void localProof(
    Object? value,
    String company,
    PaymentReviewExpectation e,
  ) {
    final p = _row(value);
    for (final alias in ['companyId', '_company']) {
      _require(p[alias] == null || p[alias] == company);
    }
    _require(
      p['id'] == e.proofId &&
          p['company_id'] == company &&
          p['invoice_id'] == e.invoiceId &&
          p['customer_id'] == e.customerId &&
          p['amount_minor'] is int &&
          p['amount_minor'] == e.amountMinor &&
          p['currency'] == e.currency &&
          p['owner_account_id'] == e.submittedBy &&
          p['destination_type'] == e.destinationType &&
          p['destination_id'] == e.destinationId,
    );
  }

  static PaymentReviewAcknowledgement local({
    required String company,
    required PaymentReviewExpectation expected,
    required String decision,
    required String actor,
    required String reference,
    required String? reason,
    required Object? proof,
    Object? collection,
    Object? voucher,
    Object? journal,
  }) {
    localProof(proof, company, expected);
    final p = _row(proof);
    _require(p['status'] == decision && p['reviewed_by'] == actor);
    if (decision == 'rejected') {
      _require(p['review_reason'] == reason?.trim());
      return PaymentReviewAcknowledgement._(expected.proofId, decision);
    }
    final c = _row(collection), v = _row(voucher), j = _row(journal);
    final op = 'proof:${expected.proofId}';
    _require(
      p['verified_received'] == true &&
          p['received_reference'] == reference.trim() &&
          p['verification_contract'] == 'manual_company_statement_v1' &&
          p['collection_id'] == op &&
          c['id'] == op &&
          p['receipt_id'] == 'invoice:$op' &&
          c['receipt_id'] == p['receipt_id'] &&
          v['id'] == p['receipt_id'] &&
          v['source'] == 'invoice' &&
          identity(v['voucher_number']) &&
          c['voucher_number'] == v['voucher_number'] &&
          identity(v['journal_id']) &&
          v['journal_id'] == j['id'],
    );
    for (final r in [c, v, j]) {
      for (final alias in ['companyId', '_company']) {
        _require(r[alias] == null || r[alias] == company);
      }
    }
    for (final r in [c, v]) {
      _require(
        r['company_id'] == company &&
            r['customer_id'] == expected.customerId &&
            r['amount_minor'] is int &&
            r['amount_minor'] == expected.amountMinor &&
            r['currency'] == expected.currency &&
            r['destination_type'] == expected.destinationType &&
            r['destination_id'] == expected.destinationId &&
            r['order_id'] == expected.invoiceId,
      );
    }
    _require(
      v['invoice_id'] == expected.invoiceId &&
          j['company_id'] == company &&
          j['currency'] == expected.currency &&
          j['total_debit'] == expected.amountMinor &&
          j['total_credit'] == expected.amountMinor,
    );
    return PaymentReviewAcknowledgement._(
      expected.proofId,
      decision,
      receiptId: v['id'],
      journalId: j['id'],
      receiptNumber: v['voucher_number'],
    );
  }
}

/// Transport-callback ordering only. Tests supply inert value maps, never a
/// real repository, financial API or ledger. This returns no bank evidence.
Future<PaymentReviewAcknowledgement> awaitPaymentReviewReply({
  required String company,
  required PaymentReviewExpectation expected,
  required String decision,
  required String? reason,
  required bool Function() isCurrent,
  required Future<Object?> Function() send,
}) async {
  void check() {
    if (!isCurrent()) throw StateError('payment_review_context_changed');
  }

  check();
  final response = await send();
  check();
  return PaymentReviewAcknowledgement.remote(
    response,
    company,
    expected,
    decision,
    reason,
  );
}

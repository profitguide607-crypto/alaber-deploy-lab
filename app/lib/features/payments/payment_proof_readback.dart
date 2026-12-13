import 'payment_review_acknowledgement.dart';

/// Database read response consistency, NOT independent bank settlement evidence.
/// Only acceptance uses this; rejection remains a separate non-receipt contract.
abstract final class PaymentProofReadback {
  static Map<String, dynamic> _map(Object? value) {
    if (value is! Map || value.keys.any((k) => k is! String)) {
      throw const FormatException('payment_readback_invalid');
    }
    final row = Map<String, dynamic>.from(value);
    for (final flag in [
      'pending',
      'local_pending',
      'requires_online_commit',
      'local_only',
      'unposted_local',
    ]) {
      if (row[flag] != null && row[flag] != false && row[flag] != 0) {
        throw const FormatException('payment_readback_pending');
      }
    }
    if (row['posted'] == false || row['posted'] == 0) {
      throw const FormatException('payment_readback_not_posted');
    }
    return row;
  }

  static void _require(bool ok) {
    if (!ok) throw const FormatException('payment_readback_mismatch');
  }

  static Map<String, dynamic> before(
    Object? value,
    String company,
    PaymentReviewExpectation expected,
  ) {
    final row = _map(value);
    _identity(row, company, expected);
    _require(
      row['proof_status'] == 'pending' &&
          row['receipt_id'] == null &&
          row['reviewed_by'] == null &&
          row['reviewed_at'] == null,
    );
    final bank = PaymentReviewAcknowledgement.identity(
      row['destination_bank_id'],
    );
    final wallet = PaymentReviewAcknowledgement.identity(
      row['destination_wallet_id'],
    );
    _require(
      bank != wallet && PaymentReviewAcknowledgement.identity(row['method_id']),
    );
    _require(
      (bank || row['destination_bank_id'] == null) &&
          (wallet || row['destination_wallet_id'] == null),
    );
    _require(expected.method != 'bank_transfer' || bank);
    _require(
      row['method_id'] == expected.methodId &&
          row['destination_bank_id'] == expected.remoteBankId &&
          row['destination_wallet_id'] == expected.remoteWalletId,
    );
    // Freeze all returned fields against late transport/client changes.
    return Map<String, dynamic>.unmodifiable(row);
  }

  static void _identity(
    Map<String, dynamic> row,
    String company,
    PaymentReviewExpectation expected,
  ) {
    _require(
      row['company_id'] == company &&
          row['proof_id'] == expected.proofId &&
          row['invoice_id'] == expected.invoiceId &&
          row['customer_id'] == expected.customerId &&
          row['submitted_by'] == expected.submittedBy &&
          row['amount_minor'] is int &&
          row['amount_minor'] == expected.amountMinor &&
          row['currency'] == expected.currency &&
          row['method'] == expected.method,
    );
    for (final alias in ['companyId', '_company']) {
      _require(row[alias] == null || row[alias] == company);
    }
  }

  static void after({
    required Object? value,
    required Map<String, dynamic> initial,
    required String company,
    required PaymentReviewExpectation expected,
    required String actor,
    required String reference,
    required PaymentReviewAcknowledgement acknowledgement,
  }) {
    final row = _map(value);
    _identity(row, company, expected);
    _require(
      acknowledgement.receiptConfirmed &&
          acknowledgement.proofId == expected.proofId &&
          actor != expected.submittedBy &&
          PaymentReviewAcknowledgement.identity(actor) &&
          row['proof_status'] == 'accepted' &&
          row['reviewed_by'] == actor &&
          PaymentReviewAcknowledgement.identity(row['reviewed_at']) &&
          row['review_reason'] == 'Receiving statement: ${reference.trim()}',
    );
    for (final key in [
      'method_id',
      'destination_bank_id',
      'destination_wallet_id',
    ]) {
      _require(row[key] == initial[key]);
    }
    _require(
      row['bank_account_id'] == initial['destination_bank_id'] &&
          row['wallet_account_id'] == initial['destination_wallet_id'],
    );
    for (final key in ['receipt_id', 'linked_receipt_id']) {
      _require(row[key] == acknowledgement.receiptId);
    }
    for (final key in ['journal_entry_id', 'linked_journal_id']) {
      _require(row[key] == acknowledgement.journalId);
    }
    _require(
      PaymentReviewAcknowledgement.identity(row['receipt_number']) &&
          row['receipt_number'] == acknowledgement.receiptNumber &&
          row['receipt_company_id'] == company &&
          row['receipt_invoice_id'] == expected.invoiceId &&
          row['receipt_customer_id'] == expected.customerId &&
          row['receipt_amount_minor'] is int &&
          row['receipt_amount_minor'] == expected.amountMinor &&
          row['receipt_currency'] == expected.currency &&
          row['receipt_method'] == expected.method &&
          row['received_by'] == actor &&
          row['posted_by'] == actor &&
          row['journal_company_id'] == company &&
          row['journal_currency'] == expected.currency &&
          row['journal_status'] == 'posted' &&
          row['source_type'] == 'payment_receipt' &&
          row['source_id'] == 'payment-proof:${expected.proofId}' &&
          row['idempotency_key'] == row['source_id'] &&
          row['total_debit_minor'] is int &&
          row['total_credit_minor'] is int &&
          row['total_debit_minor'] == expected.amountMinor &&
          row['total_credit_minor'] == expected.amountMinor,
    );
  }
}

/// Inert-callback ordering seam. A missing post-read never causes a second send.
Future<PaymentReviewAcknowledgement> awaitLinkedPaymentReadback({
  required String company,
  required PaymentReviewExpectation expected,
  required String actor,
  required String reference,
  required bool Function() isCurrent,
  required Future<Object?> Function() read,
  required Future<PaymentReviewAcknowledgement> Function() send,
}) async {
  void check() {
    if (!isCurrent()) throw StateError('payment_readback_context_changed');
  }

  check();
  final initialValue = await read();
  check();
  final initial = PaymentProofReadback.before(initialValue, company, expected);
  final ack = await send();
  check();
  final value = await read();
  check();
  PaymentProofReadback.after(
    value: value,
    initial: initial,
    company: company,
    expected: expected,
    actor: actor,
    reference: reference,
    acknowledgement: ack,
  );
  return ack;
}

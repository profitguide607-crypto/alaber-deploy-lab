import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/payments/payment_review_acknowledgement.dart';
import 'package:app/features/payments/payment_proofs_repository.dart';

// Decoder-only maps, not produced receipts, settlement evidence or DB fixtures.
void main() {
  const e = PaymentReviewExpectation(
    proofId: 'display-proof',
    invoiceId: 'display-invoice',
    customerId: 'display-customer',
    amountMinor: 1,
    currency: 'YER',
    submittedBy: 'display-sender',
    method: 'bank_transfer',
  );
  final receipt = {
    'id': 'display-receipt',
    'receipt_number': 'display-number',
    'journal_entry_id': 'display-journal',
    'company_id': 'A',
    'invoice_id': e.invoiceId,
    'customer_id': e.customerId,
    'amount_minor': 1,
    'currency': 'YER',
    'method': 'bank_transfer',
    'bank_account_id': 'display-bank',
    'idempotency_key': 'payment-proof:${e.proofId}',
  };
  for (final patch in [
    {'posted': false},
    {'status': 'pending'},
    {'status': 'rejected'},
    {'local_only': true},
    {'invoiceId': 'OTHER'},
    {'customerId': 'OTHER'},
    {'amountMinor': 2},
    {'proofId': 'OTHER'},
  ]) {
    test(
      'receipt edge $patch is not acknowledged',
      () => expect(
        () => PaymentReviewAcknowledgement.remote(
          {...receipt, ...patch},
          'A',
          e,
          'accepted',
          null,
        ),
        throwsFormatException,
      ),
    );
  }
  test(
    'proof decoder never rounds a fractional amount into a review amount',
    () {
      expect(PaymentProof.fromJson({'amount_minor': 1.9}).amountMinor, 0);
    },
  );
  test(
    'local wallet method is derived only from exact retained destination enum',
    () {
      final p = PaymentProof.fromJson({
        'destination_type': 'wallet_account',
        'owner_account_id': 'display-owner',
      });
      expect(p.transferType, 'wallet_transfer');
      expect(p.submittedBy, 'display-owner');
    },
  );
  test(
    'legacy proof with no submitter cannot pass independent-review validation',
    () {
      final p = PaymentProof.fromJson({});
      final expected = PaymentReviewExpectation(
        proofId: 'P',
        invoiceId: 'I',
        customerId: 'C',
        amountMinor: 1,
        currency: 'YER',
        submittedBy: p.submittedBy,
        method: 'bank_transfer',
      );
      expect(
        () => expected.validate(
          'P',
          'reviewer',
          'accepted',
          true,
          'display-reference',
          null,
        ),
        throwsStateError,
      );
    },
  );
}

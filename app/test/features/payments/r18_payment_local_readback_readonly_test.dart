import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/payments/payment_review_acknowledgement.dart';

// Standalone value fixtures only: never calls local payment/receipt/ledger code.
void main() {
  const e = PaymentReviewExpectation(
    proofId: 'display-proof',
    invoiceId: 'display-order',
    customerId: 'display-customer',
    amountMinor: 12,
    currency: 'YER',
    submittedBy: 'display-sender',
    method: 'bank_transfer',
    destinationType: 'bank_account',
    destinationId: 'display-bank',
  );
  const op = 'proof:display-proof', voucherId = 'invoice:proof:display-proof';
  Map<String, dynamic> proof() => {
    'id': e.proofId,
    'company_id': 'A',
    'invoice_id': e.invoiceId,
    'customer_id': e.customerId,
    'amount_minor': 12,
    'currency': 'YER',
    'owner_account_id': e.submittedBy,
    'destination_type': e.destinationType,
    'destination_id': e.destinationId,
    'status': 'accepted',
    'reviewed_by': 'display-reviewer',
    'verified_received': true,
    'received_reference': 'display-reference',
    'verification_contract': 'manual_company_statement_v1',
    'collection_id': op,
    'receipt_id': voucherId,
  };
  Map<String, dynamic> collection() => {
    'id': op,
    'company_id': 'A',
    'order_id': e.invoiceId,
    'customer_id': e.customerId,
    'amount_minor': 12,
    'currency': 'YER',
    'destination_type': e.destinationType,
    'destination_id': e.destinationId,
    'receipt_id': voucherId,
    'voucher_number': 'display-voucher',
  };
  Map<String, dynamic> voucher() => {
    ...collection(),
    'id': voucherId,
    'invoice_id': e.invoiceId,
    'source': 'invoice',
    'journal_id': 'display-journal',
  };
  Map<String, dynamic> journal() => {
    'id': 'display-journal',
    'company_id': 'A',
    'currency': 'YER',
    'total_debit': 12,
    'total_credit': 12,
  };
  PaymentReviewAcknowledgement verify({
    Object? p,
    Object? c,
    Object? v,
    Object? j,
  }) => PaymentReviewAcknowledgement.local(
    company: 'A',
    expected: e,
    decision: 'accepted',
    actor: 'display-reviewer',
    reference: 'display-reference',
    reason: null,
    proof: p ?? proof(),
    collection: c ?? collection(),
    voucher: v ?? voucher(),
    journal: j ?? journal(),
  );
  test('readback requires linked proof collection voucher journal values', () {
    final a = verify();
    expect(a.receiptConfirmed, isTrue);
    expect(a.receiptId, voucherId);
    expect(a.journalId, 'display-journal');
  });
  for (final patch in [
    {'amount_minor': 13},
    {'company_id': 'B'},
    {'invoice_id': 'OTHER'},
    {'customer_id': 'OTHER'},
    {'owner_account_id': 'OTHER'},
    {'verified_received': false},
    {'status': 'pending'},
    {'received_reference': 'OTHER'},
    {'reviewed_by': e.submittedBy},
    {'receipt_id': 'OTHER'},
    {'collection_id': 'OTHER'},
    {'verification_contract': 'screenshot-only'},
    {'destination_id': 'OTHER'},
  ]) {
    test(
      'local proof mismatch $patch cannot claim receipt',
      () => expect(
        () => verify(p: {...proof(), ...patch}),
        throwsFormatException,
      ),
    );
  }
  for (final patch in [
    {'amount_minor': 13},
    {'order_id': 'OTHER'},
    {'receipt_id': 'OTHER'},
    {'destination_type': 'wallet_account'},
    {'voucher_number': 'OTHER'},
  ]) {
    test(
      'local collection mismatch $patch cannot claim receipt',
      () => expect(
        () => verify(c: {...collection(), ...patch}),
        throwsFormatException,
      ),
    );
  }
  for (final patch in [
    {'id': 'OTHER'},
    {'invoice_id': 'OTHER'},
    {'journal_id': 'OTHER'},
    {'source': 'administrative'},
    {'company_id': 'B'},
    {'currency': 'USD'},
  ]) {
    test(
      'local voucher mismatch $patch cannot claim receipt',
      () => expect(
        () => verify(v: {...voucher(), ...patch}),
        throwsFormatException,
      ),
    );
  }
  for (final patch in [
    {'id': 'OTHER'},
    {'company_id': 'B'},
    {'currency': 'USD'},
    {'total_debit': 11},
    {'total_credit': 11},
  ]) {
    test(
      'local journal mismatch $patch cannot claim receipt',
      () => expect(
        () => verify(j: {...journal(), ...patch}),
        throwsFormatException,
      ),
    );
  }
  test('local rejected readback cannot claim a posted receipt', () {
    final a = PaymentReviewAcknowledgement.local(
      company: 'A',
      expected: e,
      decision: 'rejected',
      actor: 'display-reviewer',
      reference: '',
      reason: 'display-reason',
      proof: {
        ...proof(),
        'status': 'rejected',
        'review_reason': 'display-reason',
      },
    );
    expect(a.receiptConfirmed, isFalse);
    expect(a.receiptId, isNull);
  });
}

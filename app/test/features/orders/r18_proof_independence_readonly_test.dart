import 'package:app/features/payments/payment_proof_input.dart';
import 'package:flutter_test/flutter_test.dart';

// Input/identity contracts only. No invoice, payout or database is created.
void main() {
  test('independent reviewer is allowed by identity contract only', () {
    PaymentProofInput.requireIndependentReviewer({
      'owner_account_id': 'owner',
    }, 'reviewer');
  });
  test('submitter cannot review their own proof, including rejection', () {
    expect(
      () => PaymentProofInput.requireIndependentReviewer({
        'owner_account_id': 'owner',
      }, 'owner'),
      throwsStateError,
    );
  });
  test('missing owner and missing actor require review instead of bypass', () {
    expect(
      () => PaymentProofInput.requireIndependentReviewer({}, 'reviewer'),
      throwsStateError,
    );
    expect(
      () => PaymentProofInput.requireIndependentReviewer({
        'owner_account_id': 'owner',
      }, ''),
      throwsStateError,
    );
  });
  test('ordinary Arabic and Latin reference text is preserved', () {
    expect(PaymentProofInput.reference('  تحويل-123  '), 'تحويل-123');
    expect(PaymentProofInput.reference(' ABC ', received: true), 'ABC');
  });
  test('control characters cannot be saved as payment references', () {
    expect(() => PaymentProofInput.reference('ab\ncd'), throwsStateError);
    expect(
      () => PaymentProofInput.reference('ab\u0000cd', received: true),
      throwsStateError,
    );
  });
  test('customer and actual receipt reference minima remain distinct', () {
    expect(PaymentProofInput.reference('AB'), 'AB');
    expect(
      () => PaymentProofInput.reference('AB', received: true),
      throwsStateError,
    );
    expect(() => PaymentProofInput.reference('A' * 161), throwsStateError);
  });
}

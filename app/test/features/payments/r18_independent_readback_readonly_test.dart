import 'package:app/features/payments/payment_proof_readback.dart';
import 'package:app/features/payments/payment_review_acknowledgement.dart';
import 'package:flutter_test/flutter_test.dart';

// Display-contract maps only. No payment API, posting engine or financial DB.
void main() {
  const expected = PaymentReviewExpectation(
    proofId: 'P',
    invoiceId: 'I',
    customerId: 'C',
    amountMinor: 1,
    currency: 'YER',
    submittedBy: 'sender',
    method: 'bank_transfer',
    methodId: 'M',
    remoteBankId: 'B',
  );
  Map<String, dynamic> before() => {
    'company_id': 'A',
    'proof_id': 'P',
    'invoice_id': 'I',
    'customer_id': 'C',
    'submitted_by': 'sender',
    'amount_minor': 1,
    'currency': 'YER',
    'method': 'bank_transfer',
    'method_id': 'M',
    'proof_status': 'pending',
    'receipt_id': null,
    'reviewed_by': null,
    'reviewed_at': null,
    'destination_bank_id': 'B',
    'destination_wallet_id': null,
  };
  PaymentReviewAcknowledgement ack() => PaymentReviewAcknowledgement.remote(
    {
      'company_id': 'A',
      'invoice_id': 'I',
      'customer_id': 'C',
      'amount_minor': 1,
      'currency': 'YER',
      'method': 'bank_transfer',
      'idempotency_key': 'payment-proof:P',
      'id': 'display-receipt',
      'receipt_number': 'display-number',
      'journal_entry_id': 'display-journal',
      'bank_account_id': 'B',
    },
    'A',
    expected,
    'accepted',
    null,
  );
  Map<String, dynamic> after() => {
    ...before(),
    'proof_status': 'accepted',
    'reviewed_by': 'reviewer',
    'reviewed_at': 'display-time',
    'review_reason': 'Receiving statement: display-ref',
    'receipt_id': 'display-receipt',
    'linked_receipt_id': 'display-receipt',
    'journal_entry_id': 'display-journal',
    'linked_journal_id': 'display-journal',
    'bank_account_id': 'B',
    'wallet_account_id': null,
    'receipt_number': 'display-number',
    'receipt_company_id': 'A',
    'receipt_invoice_id': 'I',
    'receipt_customer_id': 'C',
    'receipt_amount_minor': 1,
    'receipt_currency': 'YER',
    'receipt_method': 'bank_transfer',
    'received_by': 'reviewer',
    'posted_by': 'reviewer',
    'journal_company_id': 'A',
    'journal_currency': 'YER',
    'journal_status': 'posted',
    'source_type': 'payment_receipt',
    'source_id': 'payment-proof:P',
    'idempotency_key': 'payment-proof:P',
    'total_debit_minor': 1,
    'total_credit_minor': 1,
  };
  void verify(Object? value) => PaymentProofReadback.after(
    value: value,
    initial: PaymentProofReadback.before(before(), 'A', expected),
    company: 'A',
    expected: expected,
    actor: 'reviewer',
    reference: 'display-ref',
    acknowledgement: ack(),
  );

  test(
    'full inert linking accepts consistency but is not bank evidence',
    () => verify(after()),
  );
  for (final entry in {
    'company_id': 'B',
    'proof_id': 'Q',
    'invoice_id': 'other',
    'customer_id': 'other',
    'submitted_by': 'other',
    'amount_minor': 2,
    'currency': 'USD',
    'method': 'wallet_transfer',
    'method_id': 'other',
    'destination_bank_id': 'other',
    'destination_wallet_id': 'wallet',
    'proof_status': 'accepted',
    'reviewed_by': 'other',
    'reviewed_at': 'time',
    'receipt_id': 'already-reviewed',
  }.entries) {
    test(
      'before read ${entry.key} mismatch prevents send',
      () => expect(
        () => PaymentProofReadback.before(
          {...before(), entry.key: entry.value},
          'A',
          expected,
        ),
        throwsFormatException,
      ),
    );
  }
  for (final entry in {
    'company_id': 'B',
    'proof_id': 'other',
    'invoice_id': 'other',
    'customer_id': 'other',
    'submitted_by': 'other',
    'amount_minor': 2,
    'currency': 'USD',
    'method': 'wallet_transfer',
    'method_id': 'other',
    'destination_bank_id': 'other',
    'destination_wallet_id': 'wallet',
    'proof_status': 'pending',
    'reviewed_by': 'sender',
    'reviewed_at': '',
    'review_reason': 'other-ref',
    'receipt_id': 'other',
    'linked_receipt_id': 'other',
    'journal_entry_id': 'other',
    'linked_journal_id': 'other',
    'bank_account_id': 'other',
    'wallet_account_id': 'other',
    'receipt_number': '',
    'receipt_company_id': 'B',
    'receipt_invoice_id': 'other',
    'receipt_customer_id': 'other',
    'receipt_amount_minor': 2,
    'receipt_currency': 'USD',
    'receipt_method': 'cash',
    'received_by': 'other',
    'posted_by': 'other',
    'journal_company_id': 'B',
    'journal_currency': 'USD',
    'journal_status': 'draft',
    'source_type': 'other',
    'source_id': 'other',
    'idempotency_key': 'other',
    'total_debit_minor': 2,
    'total_credit_minor': 2,
  }.entries) {
    test(
      'after read ${entry.key} mismatch cannot claim receipt',
      () => expect(
        () => verify({...after(), entry.key: entry.value}),
        throwsFormatException,
      ),
    );
  }
  for (final value in [null, [], '', <String, dynamic>{}]) {
    test(
      'missing snapshot ${value.runtimeType} fails closed',
      () => expect(() => verify(value), throwsFormatException),
    );
  }
  for (final flag in [
    'pending',
    'local_pending',
    'requires_online_commit',
    'local_only',
    'unposted_local',
  ]) {
    test(
      'pending flag $flag is never a readback',
      () =>
          expect(() => verify({...after(), flag: true}), throwsFormatException),
    );
  }
  test('pre read freezes method identity', () {
    final value = before();
    final frozen = PaymentProofReadback.before(value, 'A', expected);
    value['method_id'] = 'changed';
    expect(frozen['method_id'], 'M');
    expect(() => frozen['method_id'] = 'other', throwsUnsupportedError);
  });
  test('read send read order without a real transport', () async {
    final steps = <String>[];
    var reads = 0;
    final result = await awaitLinkedPaymentReadback(
      company: 'A',
      expected: expected,
      actor: 'reviewer',
      reference: 'display-ref',
      isCurrent: () => true,
      read: () async {
        steps.add('read');
        return reads++ == 0 ? before() : after();
      },
      send: () async {
        steps.add('send');
        return ack();
      },
    );
    expect(steps, ['read', 'send', 'read']);
    expect(result.receiptConfirmed, true);
  });
  test('post read failure never repeats the command', () async {
    var reads = 0, sends = 0;
    await expectLater(
      awaitLinkedPaymentReadback(
        company: 'A',
        expected: expected,
        actor: 'reviewer',
        reference: 'display-ref',
        isCurrent: () => true,
        read: () async {
          if (reads++ == 0) return before();
          throw StateError('read unavailable');
        },
        send: () async {
          sends++;
          return ack();
        },
      ),
      throwsStateError,
    );
    expect(sends, 1);
  });
  test('stale pre read forbids even inert send', () async {
    var current = true, sends = 0;
    await expectLater(
      awaitLinkedPaymentReadback(
        company: 'A',
        expected: expected,
        actor: 'reviewer',
        reference: 'display-ref',
        isCurrent: () => current,
        read: () async {
          current = false;
          return before();
        },
        send: () async {
          sends++;
          return ack();
        },
      ),
      throwsStateError,
    );
    expect(sends, 0);
  });
  test('stale after send performs no readback publication or retry', () async {
    var current = true, reads = 0;
    await expectLater(
      awaitLinkedPaymentReadback(
        company: 'A',
        expected: expected,
        actor: 'reviewer',
        reference: 'display-ref',
        isCurrent: () => current,
        read: () async {
          reads++;
          return before();
        },
        send: () async {
          current = false;
          return ack();
        },
      ),
      throwsStateError,
    );
    expect(reads, 1);
  });
  test(
    'nonempty but different receipt number cannot pass',
    () => expect(
      () => verify({...after(), 'receipt_number': 'different-number'}),
      throwsFormatException,
    ),
  );
  for (final posted in [false, 0]) {
    test(
      'explicit nonposted $posted cannot pass',
      () => expect(
        () => verify({...after(), 'posted': posted}),
        throwsFormatException,
      ),
    );
  }
}

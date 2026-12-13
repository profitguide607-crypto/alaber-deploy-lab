import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/payments/payment_review_acknowledgement.dart';

// Inert fixtures exercise decoding/order only, NOT proof of any money or entry.
void main() {
  const e = PaymentReviewExpectation(
    proofId: 'proof-display',
    invoiceId: 'invoice-display',
    customerId: 'customer-display',
    amountMinor: 12,
    currency: 'YER',
    submittedBy: 'sender-display',
    method: 'bank_transfer',
  );
  Map<String, dynamic> receipt() => {
    'id': 'receipt-display',
    'company_id': 'A',
    'invoice_id': e.invoiceId,
    'customer_id': e.customerId,
    'amount_minor': 12,
    'currency': 'YER',
    'method': 'bank_transfer',
    'idempotency_key': 'payment-proof:${e.proofId}',
    'receipt_number': 'number-display',
    'journal_entry_id': 'journal-display',
    'bank_account_id': 'bank-display',
    'wallet_account_id': null,
  };
  PaymentReviewAcknowledgement verify(Object? value) =>
      PaymentReviewAcknowledgement.remote(value, 'A', e, 'accepted', null);
  for (final entry in <String, Object?>{
    'empty': {},
    'null': null,
    'list': [],
    'wrong invoice': {...receipt(), 'invoice_id': 'OTHER'},
    'wrong customer': {...receipt(), 'customer_id': 'OTHER'},
    'wrong company': {...receipt(), 'company_id': 'B'},
    'conflicting scope': {...receipt(), 'companyId': 'B'},
    'wrong amount': {...receipt(), 'amount_minor': 11},
    'fraction amount': {...receipt(), 'amount_minor': 12.1},
    'wrong currency': {...receipt(), 'currency': 'USD'},
    'wrong method': {...receipt(), 'method': 'cash'},
    'wrong proof link': {
      ...receipt(),
      'idempotency_key': 'payment-proof:OTHER',
    },
    'missing receipt': {...receipt(), 'id': null},
    'empty number': {...receipt(), 'receipt_number': ''},
    'missing journal': {...receipt(), 'journal_entry_id': null},
    'pending': {...receipt(), 'local_pending': true},
    'ambiguous pending': {...receipt(), 'pending': 'unknown'},
    'online commit required': {...receipt(), 'requires_online_commit': true},
    'no destination': {...receipt(), 'bank_account_id': null},
    'two destinations': {...receipt(), 'wallet_account_id': 'wallet-display'},
  }.entries) {
    test(
      'receipt acknowledgement rejects ${entry.key}',
      () => expect(() => verify(entry.value), throwsFormatException),
    );
  }
  test('exact receipt link returns typed confirmation, not independent bank evidence', () {
    final ack = verify(receipt());
    expect(ack.proofId, e.proofId);
    expect(ack.receiptConfirmed, isTrue);
    expect(ack.receiptId, 'receipt-display');
    expect(ack.journalId, 'journal-display');
  });
  for (final patch in [
    {'proofId': 'OTHER'},
    {'companyId': 'B'},
    {'status': 'pending'},
    {'reason': 'different'},
    {'local_pending': true},
  ]) {
    test(
      'rejection must acknowledge original proof and reason $patch',
      () => expect(
        () => PaymentReviewAcknowledgement.remote(
          {
            'proofId': e.proofId,
            'companyId': 'A',
            'status': 'rejected',
            'reason': 'display reason',
            ...patch,
          },
          'A',
          e,
          'rejected',
          'display reason',
        ),
        throwsFormatException,
      ),
    );
  }
  test('rejected review does not claim a linked receipt', () {
    final ack = PaymentReviewAcknowledgement.remote(
      {
        'proofId': e.proofId,
        'companyId': 'A',
        'status': 'rejected',
        'reason': 'display reason',
      },
      'A',
      e,
      'rejected',
      'display reason',
    );
    expect(ack.receiptConfirmed, isFalse);
    expect(ack.receiptId, isNull);
  });
  test('no independent reviewer or no manual reference fails pre-submit validation', () {
    expect(
      () => e.validate(
        e.proofId,
        e.submittedBy,
        'accepted',
        true,
        'reference',
        null,
      ),
      throwsStateError,
    );
    expect(
      () => e.validate(
        e.proofId,
        'reviewer-display',
        'accepted',
        false,
        'reference',
        null,
      ),
      throwsStateError,
    );
    expect(
      () => e.validate(
        e.proofId,
        'reviewer-display',
        'accepted',
        true,
        'x',
        null,
      ),
      throwsStateError,
    );
    expect(
      () =>
          e.validate(e.proofId, 'reviewer-display', 'rejected', false, '', 'x'),
      throwsStateError,
    );
  });
  test(
    'late receipt after context switch is never surfaced as success',
    () async {
      var current = true;
      final done = Completer<Object?>();
      final result = awaitPaymentReviewReply(
        company: 'A',
        expected: e,
        decision: 'accepted',
        reason: null,
        isCurrent: () => current,
        send: () => done.future,
      );
      current = false;
      final assertion = expectLater(result, throwsStateError);
      done.complete(receipt());
      await assertion;
    },
  );
  test('stale before send invokes no callback', () async {
    var calls = 0;
    await expectLater(
      awaitPaymentReviewReply(
        company: 'A',
        expected: e,
        decision: 'accepted',
        reason: null,
        isCurrent: () => false,
        send: () async {
          calls++;
          return receipt();
        },
      ),
      throwsStateError,
    );
    expect(calls, 0);
  });
  test('lost transport reply propagates without automatic retry', () async {
    var calls = 0;
    await expectLater(
      awaitPaymentReviewReply(
        company: 'A',
        expected: e,
        decision: 'accepted',
        reason: null,
        isCurrent: () => true,
        send: () async {
          calls++;
          throw TimeoutException('callback-only');
        },
      ),
      throwsA(isA<TimeoutException>()),
    );
    expect(calls, 1);
  });
  test('blank200 cannot become linked receipt success', () async {
    await expectLater(
      awaitPaymentReviewReply(
        company: 'A',
        expected: e,
        decision: 'accepted',
        reason: null,
        isCurrent: () => true,
        send: () async => null,
      ),
      throwsFormatException,
    );
  });
}

import 'package:app/features/shipping/delivery_service_area.dart';
import 'package:app/features/payments/payment_proof_input.dart';
import 'package:app/features/payments/payment_destination_profile.dart';
import 'package:flutter_test/flutter_test.dart';

// Pure contracts: no database, order, payment receipt or business operation.
void main() {
  void address({
    String? selected = 'الحي أ',
    bool active = true,
    String currency = 'YER',
    String line = 'عنوان واضح',
  }) => DeliveryServiceArea.requireCompatible(
    active: active,
    currency: currency,
    orderCurrency: 'YER',
    policy: 'listed',
    areas: ['الحي أ', 'الحي ب'],
    selected: selected,
    address: line,
  );
  test(
    'administrator-listed structured address zone is accepted',
    () => address(),
  );
  test('missing or incompatible zone is rejected at execution boundary', () {
    expect(() => address(selected: null), throwsStateError);
    expect(() => address(selected: 'خارج النطاق'), throwsStateError);
  });
  test('inactive category wrong currency and missing address fail closed', () {
    expect(() => address(active: false), throwsStateError);
    expect(() => address(currency: 'USD'), throwsStateError);
    expect(() => address(line: ''), throwsStateError);
  });
  test('legacy unrestricted policy does not fabricate a service area', () {
    DeliveryServiceArea.requireCompatible(
      active: true,
      currency: 'YER',
      orderCurrency: 'YER',
      policy: 'all',
      areas: [],
      selected: null,
      address: 'عنوان واضح',
    );
    expect(() => DeliveryServiceArea.validate('listed', []), throwsStateError);
  });
  test('duplicate or invalid service-zone policy cannot be published', () {
    expect(
      () => DeliveryServiceArea.validate('listed', ['A', 'a']),
      throwsStateError,
    );
    expect(() => DeliveryServiceArea.validate('all', ['A']), throwsStateError);
    expect(() => DeliveryServiceArea.validate('unknown', []), throwsStateError);
  });
  test('partial proof amount remains a claim within current outstanding', () {
    expect(PaymentProofInput.amount(50, 175), 50);
    expect(PaymentProofInput.amount(null, 175), 175);
  });
  test('overpayment fractions zero and stale zero-balance are rejected', () {
    for (final amount in [176, 0, -1, 2.5]) {
      expect(() => PaymentProofInput.amount(amount, 175), throwsStateError);
    }
    expect(() => PaymentProofInput.amount(1, 0), throwsStateError);
  });
  test(
    'company-required sender account cannot be omitted or contain controls',
    () {
      expect(
        () => PaymentProofInput.details({'requireSenderAccount': true}),
        throwsStateError,
      );
      expect(
        () => PaymentProofInput.details({}, senderAccount: 'abc\nsecret'),
        throwsStateError,
      );
      expect(
        PaymentProofInput.details({
          'revision': 3,
        }, senderAccount: '1234')['requirements_revision'],
        3,
      );
    },
  );
  test(
    'required attachment rejects absent unsupported and external references',
    () {
      expect(
        () => PaymentProofInput.details({'requireAttachment': true}),
        throwsStateError,
      );
      expect(
        () => PaymentProofInput.details(
          {},
          attachment: 'https://storage.example/image.png',
        ),
        throwsStateError,
      );
      expect(
        () => PaymentProofInput.details(
          {},
          attachment: 'data:text/html;base64,AAAA',
        ),
        throwsStateError,
      );
    },
  );
  test('old profiles preserve defaults while QR obeys account publication', () {
    final old = PaymentDestinationProfile.fromJson({});
    expect(old.requireSenderAccount, false);
    expect(old.requireAttachment, false);
    final hidden = PaymentDestinationProfile.fromJson({
      'qrImage': 'test-image',
      'requireSenderAccount': true,
    });
    expect(hidden.publicFields(legacyInstructions: '')['qr_image'], '');
    expect(
      hidden.publicFields(legacyInstructions: '')['require_sender_account'],
      true,
    );
  });
}

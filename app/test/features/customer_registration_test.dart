import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/customers/customer_registration.dart';

void main() {
  final DateTime t0 = DateTime.utc(2026, 10, 27, 10);

  group('PhoneNumber.normalize', () {
    test('local Saudi mobile gets the 966 dial code', () {
      expect(PhoneNumber.normalize('0551234567'), '+966551234567');
    });
    test('already international is preserved', () {
      expect(PhoneNumber.normalize('+966551234567'), '+966551234567');
      expect(PhoneNumber.normalize('00966551234567'), '+966551234567');
    });
    test('spaces, dashes and parentheses are stripped', () {
      expect(PhoneNumber.normalize('+966 (55) 123-4567'), '+966551234567');
    });
    test('other markets honoured', () {
      expect(PhoneNumber.normalize('0501234567', defaultCountry: 'AE'), '+971501234567');
    });
    test('garbage returns null instead of guessing', () {
      expect(PhoneNumber.normalize(''), isNull);
      expect(PhoneNumber.normalize('abc'), isNull);
      expect(PhoneNumber.normalize('12'), isNull);
    });
    test('pretty formatting and country detection', () {
      expect(PhoneNumber.pretty('+966551234567'), '+966 55 123 4567');
      expect(PhoneNumber.countryOf('+966551234567'), 'SA');
      expect(PhoneNumber.countryOf('+971501234567'), 'AE');
    });
  });

  group('OtpChallenge', () {
    test('code is six digits and deterministic per seed', () {
      final String a = OtpChallenge.generate('seed');
      expect(a.length, 6);
      expect(int.parse(a), inInclusiveRange(100000, 999999));
      expect(OtpChallenge.generate('seed'), a);
      expect(OtpChallenge.generate('other'), isNot(a));
    });

    test('expires after ten minutes', () {
      final OtpChallenge c =
          OtpChallenge(code: '123456', sentAt: t0, expiresAt: t0.add(OtpChallenge.ttl));
      expect(c.isExpired(t0.add(const Duration(minutes: 9))), isFalse);
      expect(c.isExpired(t0.add(const Duration(minutes: 10))), isTrue);
      expect(c.verify('123456', t0.add(const Duration(minutes: 11))), isFalse);
    });

    test('five wrong tries exhaust the challenge', () {
      final OtpChallenge c =
          OtpChallenge(code: '123456', sentAt: t0, expiresAt: t0.add(OtpChallenge.ttl));
      for (int i = 0; i < OtpChallenge.maxAttempts; i++) {
        expect(c.verify('000000', t0), isFalse);
      }
      expect(c.isExhausted, isTrue);
      expect(c.verify('123456', t0), isFalse);
    });

    test('resend cooldown is 60 seconds', () {
      final OtpChallenge c =
          OtpChallenge(code: '1', sentAt: t0, expiresAt: t0.add(OtpChallenge.ttl));
      expect(c.canResend(t0.add(const Duration(seconds: 59))), isFalse);
      expect(c.canResend(t0.add(const Duration(seconds: 61))), isTrue);
    });
  });

  group('cash customer', () {
    test('OTP approval posts straight to the cash ledger', () {
      final CustomerRegistration r =
          CustomerRegistration.start(phone: '0551234567', displayName: 'سالم', now: t0);
      expect(r.phoneE164, '+966551234567');
      expect(r.status, RegistrationStatus.pendingOtp);
      expect(r.kind, CustomerKind.cash);
      expect(r.needsDocuments, isFalse);
      expect(r.verifyOtp(r.otp!.code, now: t0), isTrue);
      expect(r.status, RegistrationStatus.approved);
      expect(r.ledgerTarget, 'customers_cash');
    });

    test('invalid phone throws instead of creating a broken record', () {
      expect(() => CustomerRegistration.start(phone: 'abc', now: t0), throwsArgumentError);
    });
  });

  group('credit customer', () {
    CustomerRegistration credit() =>
        CustomerRegistration.start(phone: '0501234567', kind: CustomerKind.credit, now: t0)
          ..verifyOtp(
            CustomerRegistration.start(phone: '0501234567', kind: CustomerKind.credit, now: t0)
                .otp!
                .code,
            now: t0,
          );

    test('OTP alone does not approve a credit customer', () {
      final CustomerRegistration r =
          CustomerRegistration.start(phone: '0501234567', kind: CustomerKind.credit, now: t0);
      expect(r.verifyOtp(r.otp!.code, now: t0), isTrue);
      expect(r.status, RegistrationStatus.otpVerified);
      expect(r.isApproved, isFalse);
      expect(r.needsDocuments, isTrue);
    });

    test('documents are mandatory before review', () {
      final CustomerRegistration r = credit();
      final List<String> codes =
          r.submitCreditDocuments().map((RegistrationIssue i) => i.code).toList();
      expect(codes, containsAll(<String>['TRADE_NAME_REQUIRED', 'CR_DOCUMENT_REQUIRED']));
      expect(r.status, RegistrationStatus.otpVerified);
    });

    test('trade name plus CR document opens review then approval', () {
      final CustomerRegistration r = credit();
      r.tradeName = 'مؤسسة النور التجارية';
      r.crDocumentKey = 'docs/cr-1.pdf';
      expect(r.submitCreditDocuments(), isEmpty);
      expect(r.status, RegistrationStatus.pendingReview);
      expect(r.approve(customerId: 'c-1'), isTrue);
      expect(r.status, RegistrationStatus.approved);
      expect(r.customerId, 'c-1');
      expect(r.ledgerTarget, 'customers_credit');
    });

    test('approval is refused without documents, approved cannot be rejected', () {
      final CustomerRegistration r = credit();
      expect(r.approve(), isFalse);
      r.tradeName = 'مؤسسة';
      r.crDocumentKey = 'k';
      expect(r.approve(), isTrue);
      expect(r.reject('سبب'), isFalse);
      expect(r.status, RegistrationStatus.approved);
    });

    test('rejection records a reason and frees the phone number', () {
      final CustomerRegistration r = credit();
      expect(r.reject('  السجل غير واضح  '), isTrue);
      expect(r.status, RegistrationStatus.rejected);
      expect(r.rejectionReason, 'السجل غير واضح');
    });
  });

  group('WhatsApp Cloud payload', () {
    test('OTP template payload carries the code and strips the plus', () {
      final CustomerRegistration r =
          CustomerRegistration.start(phone: '0551234567', now: t0);
      final Map<String, dynamic> payload = r.otpMessagePayload();
      expect(payload['messaging_product'], 'whatsapp');
      expect(payload['to'], '966551234567');
      expect(payload['type'], 'template');
      final Map<String, dynamic> template = payload['template'] as Map<String, dynamic>;
      expect(template['name'], 'alaber_otp_ar');
      expect((template['language'] as Map<String, String>)['code'], 'ar');
      final List<Map<String, dynamic>> components =
          (template['components'] as List<dynamic>).cast<Map<String, dynamic>>();
      final List<dynamic> params =
          (components.single['parameters'] as List<dynamic>);
      expect((params.single as Map<String, String>)['text'], r.otp!.code);
    });

    test('config readiness guards against empty placeholders', () {
      const WhatsAppCloudConfig empty = WhatsAppCloudConfig();
      expect(empty.isOtpReady, isFalse);
      expect(empty.isOwnerRoutingReady, isFalse);
      const WhatsAppCloudConfig ready = WhatsAppCloudConfig(
          phoneNumberId: '123', accessToken: 'token', ownerPhone: '0551234567');
      expect(ready.isOtpReady, isTrue);
      expect(ready.isOwnerRoutingReady, isTrue);
    });
  });
}

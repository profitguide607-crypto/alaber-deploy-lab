import 'package:app/core/session/device_identity_keys.dart';
import 'package:app/features/auth/device_auth_failure_message.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final expected = <String, String>{
    'device_identity_cancelled': 'أُلغي التأكيد',
    'device_identity_locked': 'البصمة مقفلة مؤقتًا. حاول لاحقًا',
    'device_identity_not_enrolled': 'فعّل البصمة من إعدادات الهاتف أولًا',
    'device_identity_unavailable': 'البصمة غير متاحة على هذا الجهاز',
    'device_identity_hardware_required': 'البصمة غير متاحة على هذا الجهاز',
    'device_identity_key_unavailable': 'أعد تفعيل البصمة من حسابك',
    'device_identity_binding_changed': 'أعد تفعيل البصمة من حسابك',
    'device_identity_profile_changed': 'أعد تفعيل البصمة من حسابك',
    'device_identity_invalid': 'أعد تفعيل البصمة من حسابك',
    'device_identity_revoked': 'أعد تفعيل البصمة من حسابك',
    'device_identity_context_changed': 'تغيّر الحساب. أعد المحاولة',
    'secure_storage_unavailable': 'تعذّر الحفظ الآمن. أعد المحاولة',
    'device_identity_record_not_persisted': 'تعذّر الحفظ الآمن. أعد المحاولة',
    'device_identity_signing_failed': 'تعذّر تأكيد البصمة. أعد المحاولة',
    'device_identity_signature_invalid': 'تعذّر تأكيد البصمة. أعد المحاولة',
    'device_identity_authentication_failed': 'تعذّر تأكيد البصمة. أعد المحاولة',
    'local_write_blocked_during_maintenance': 'انتظر اكتمال العملية الجارية',
    'device_identity_busy': 'أكمل التأكيد المفتوح أولًا',
    'invalid_credentials': 'كلمة المرور غير صحيحة',
    'registration_phone_invalid': 'تحقق من الهاتف أو البريد',
    'contact_already_registered': 'الحساب موجود. سجّل الدخول',
  };
  for (final entry in expected.entries) {
    test('${entry.key} has actionable private Arabic and English output', () {
      final error = PlatformException(
        code: entry.key,
        message: 'private-key token@example.test INTERNAL_FAILURE',
        details: {'token': 'secret'},
      );
      expect(deviceAuthFailureMessage(error, arabic: true), entry.value);
      expect(
        deviceAuthFailureMessage(StateError(entry.key), arabic: true),
        entry.value,
      );
      final en = deviceAuthFailureMessage(error, arabic: false);
      expect(en, isNotEmpty);
      expect(en.contains('secret'), isFalse);
      expect(en.contains('INTERNAL'), isFalse);
      expect(en.contains(entry.key), isFalse);
      if (entry.key != 'device_identity_cancelled') {
        expect(en, isNot('Verification cancelled'));
      }
    });
  }
  test('typed key loss and malformed contact have distinct actions', () {
    expect(
      deviceAuthFailureMessage(const IdentityKeyUnavailable(), arabic: true),
      'أعد تفعيل البصمة من حسابك',
    );
    expect(
      deviceAuthFailureMessage(
        const FormatException('private raw contact'),
        arabic: true,
      ),
      'تحقق من الهاتف أو البريد',
    );
  });
  for (final action in DeviceAuthAction.values) {
    test(
      'unknown $action never prints sensitive details or claims cancellation',
      () {
        for (final ar in [true, false]) {
          final result = deviceAuthFailureMessage(
            Exception('secret-token-123'),
            arabic: ar,
            action: action,
          );
          expect(result.contains('secret'), isFalse);
          expect(result.contains('Exception'), isFalse);
          expect(result, isNot('Verification cancelled'));
          expect(result, isNot('أُلغي التأكيد'));
        }
      },
    );
  }
}

import 'package:flutter/services.dart';

import '../../core/session/device_identity_keys.dart';

enum DeviceAuthAction { login, enroll, register }

/// Public, localized actions only. Never echo native messages, identifiers,
/// secure-store payloads, tokens, keys, stack traces or unknown exception text.
String deviceAuthFailureMessage(
  Object error, {
  required bool arabic,
  DeviceAuthAction action = DeviceAuthAction.login,
}) {
  final code = error is PlatformException
      ? error.code
      : error is StateError
      ? error.message.toString()
      : error is IdentityKeyUnavailable
      ? 'device_identity_key_unavailable'
      : error is FormatException
      ? 'registration_contact_invalid'
      : '';
  String t(String ar, String en) => arabic ? ar : en;
  return switch (code) {
    'invalid_credentials' => t('كلمة المرور غير صحيحة', 'Incorrect password'),
    'contact_already_registered' || 'duplicate_contact_confirmation_required' =>
      t('الحساب موجود. سجّل الدخول', 'Account exists. Sign in'),
    'registration_contact_invalid' || 'registration_phone_invalid' => t(
      'تحقق من الهاتف أو البريد',
      'Check phone or email',
    ),
    'device_identity_cancelled' => t('أُلغي التأكيد', 'Verification cancelled'),
    'device_identity_locked' => t(
      'البصمة مقفلة مؤقتًا. حاول لاحقًا',
      'Biometrics locked. Try later',
    ),
    'device_identity_not_enrolled' => t(
      'فعّل البصمة من إعدادات الهاتف أولًا',
      'Set up fingerprint in device settings first',
    ),
    'device_identity_unavailable' || 'device_identity_hardware_required' => t(
      'البصمة غير متاحة على هذا الجهاز',
      'Biometrics unavailable on this device',
    ),
    'device_identity_key_unavailable' ||
    'device_identity_binding_changed' ||
    'device_identity_profile_changed' ||
    'device_identity_invalid' ||
    'device_identity_revoked' => t(
      'أعد تفعيل البصمة من حسابك',
      'Enable fingerprint again from your account',
    ),
    'device_identity_signature_invalid' ||
    'device_identity_signing_failed' ||
    'device_identity_authentication_failed' => t(
      'تعذّر تأكيد البصمة. أعد المحاولة',
      'Could not verify fingerprint. Retry',
    ),
    'device_identity_context_changed' ||
    'registration_context_changed' ||
    'local_login_context_changed' ||
    'device_identity_sign_out_required' => t(
      'تغيّر الحساب. أعد المحاولة',
      'Account changed. Retry',
    ),
    'device_identity_busy' => t(
      'أكمل التأكيد المفتوح أولًا',
      'Finish the open verification first',
    ),
    'secure_storage_unavailable' ||
    'device_identity_record_not_persisted' ||
    'device_identity_audit_not_persisted' => t(
      'تعذّر الحفظ الآمن. أعد المحاولة',
      'Secure saving failed. Retry',
    ),
    'local_write_blocked_during_maintenance' => t(
      'انتظر اكتمال العملية الجارية',
      'Wait for the current operation',
    ),
    _ => switch (action) {
      DeviceAuthAction.register => t(
        'تعذر إنشاء الحساب. أعد المحاولة',
        'Unable to create account. Retry',
      ),
      DeviceAuthAction.enroll => t(
        'تعذّر تفعيل البصمة. أعد المحاولة',
        'Unable to enable fingerprint. Retry',
      ),
      DeviceAuthAction.login => t(
        'تعذّر الدخول بالبصمة. أعد المحاولة',
        'Unable to sign in with fingerprint. Retry',
      ),
    },
  };
}

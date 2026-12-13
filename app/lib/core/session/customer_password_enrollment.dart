part of 'device_identity_service.dart';

bool validPasswordCustomer(Map<String, dynamic> row) =>
    row['id'] is String &&
    (row['id'] as String).startsWith('local-customer:') &&
    row['credential_mode'] == 'password-v1' &&
    row['local_only'] == true &&
    row['is_local_admin'] == false &&
    row['is_guest'] == false &&
    row['is_active'] == true &&
    row['local_credential_id'] is String &&
    DeviceCustomerScopes.valid(row['companyRoles']);

extension CustomerPasswordEnrollment on DeviceIdentityService {
  /// The existing password field creates a customer, never staff or a fallback
  /// for an existing biometric principal. No network, plaintext password or
  /// business mutation. Secure verifier is staged before the atomic profile.
  Future<SessionUser> enrollPasswordCustomer({
    required String name,
    required String contact,
    required String password,
    required Future<String> Function(String, String, void Function()) stage,
    String accountKind = 'customer',
    Future<void> Function()? beforeCommit,
    void Function(String)? commitSession,
  }) => _run(() async {
    final label = name.trim();
    if (label.length < 2 ||
        label.length > 120 ||
        RegExp(r'[\x00-\x1f\x7f]').hasMatch(label)) {
      identityFail('registration_name_invalid');
    }
    if (password.length < 12 || password.length > 256) {
      identityFail('password_too_short');
    }
    if (!['customer', 'merchant'].contains(accountKind)) identityFail();
    final number = DeviceIdentityLookup.contact(contact);
    void unique() {
      for (final row in store.list('session_user')) {
        for (final field in ['phone', 'email', 'login_identifier']) {
          final raw = row[field];
          if (raw is! String || raw.isEmpty) continue;
          String? normalized;
          try {
            normalized = DeviceIdentityLookup.contact(raw);
          } catch (_) {
            /* legacy identifiers are not contact aliases */
          }
          if (normalized == number) identityFail('contact_already_registered');
        }
      }
    }

    check();
    unique();
    final account = 'local-customer:${identityRandom()}';
    final credential = await stage(account, password, check);
    check();
    unique();
    final profile = <String, dynamic>{
      'id': account,
      'email': number.contains('@') ? number : '',
      'phone': number.contains('@') ? null : number,
      'login_phone': number.contains('@') ? null : number,
      'login_identifier': number,
      'display_name': label,
      'credential_mode': 'password-v1',
      'local_credential_id': credential,
      'local_only': true,
      'is_local_admin': false,
      'is_guest': false,
      'is_active': true,
      'must_change_password': false,
      'companyRoles': DeviceCustomerScopes.forLocalStores(store),
      'requested_account_kind': accountKind,
      'account_kind_status': accountKind == 'merchant'
          ? 'pending_review'
          : 'customer',
      'phone_ownership_verified': false,
      'email_ownership_verified': false,
    };
    if (beforeCommit != null) await beforeCommit();
    database.transaction(() {
      check();
      unique();
      store.put(type: 'session_user', id: account, payload: profile);
      if (identityDigest(store.get('session_user', account) ?? {}) !=
          identityDigest(profile)) {
        identityFail('customer_profile_not_persisted');
      }
      store.put(
        type: 'identity_audit_v1',
        id: identityRandom(),
        payload: {
          'account': account,
          'action': 'enroll-password-customer',
          'at': now().toUtc().toIso8601String(),
        },
      );
      commitSession?.call(account);
    });
    return SessionUser.fromJson(profile);
  });
}

import 'dart:convert';

import '../database/local_database.dart';
import '../database/local_entity_store.dart';
import '../authorization/access_registry.dart';
import '../../features/auth/auth_repository.dart';
import 'device_identity_crypto.dart';
import 'device_identity_keys.dart';
import 'device_identity_trust.dart';
import 'session_storage.dart';
import 'local_auth_service.dart';

part 'device_identity_lookup.dart';
part 'device_identity_customer_scope.dart';
part 'customer_password_enrollment.dart';
part 'device_identity_auto_recovery.dart';
part 'device_identity_recovery.dart';
part 'existing_account_biometrics.dart';

class IdentityEnrollment {
  const IdentityEnrollment(this.user, this.recoveryCode);
  final SessionUser user;

  /// Returned once to the local UI; never logged, persisted as plaintext or sent.
  final String recoveryCode;
}

/// Uses the existing identity entity store only; never business tables/outbox.
/// Local-first identity is NOT proof of SIM ownership or cloud enrollment.
class DeviceIdentityService {
  DeviceIdentityService(
    this.database,
    this.keys,
    this.trust,
    this.isCurrent, {
    DateTime Function()? clock,
  }) : now = clock ?? DateTime.now;
  final LocalDatabase database;
  final IdentityDeviceKeys keys;
  final IdentityTrustStore trust;
  final bool Function() isCurrent;
  final DateTime Function() now;
  bool _busy = false;
  static final Set<LocalDatabase> _activeDatabases = <LocalDatabase>{};
  LocalEntityStore get store => LocalEntityStore(database);
  void check() {
    if (!isCurrent() ||
        database.isClosed ||
        database.isMaintenanceActive ||
        database.requiresRestoreReview) {
      throw LocalWriteBlocked('device_identity_context_changed');
    }
  }

  Future<T> _run<T>(Future<T> Function() work) async {
    if (_busy || !_activeDatabases.add(database)) {
      identityFail('device_identity_busy');
    }
    _busy = true;
    final fence = database.networkFenceToken;
    try {
      check();
      return await database.guardDeferredWrites(
        work,
        isCurrent: () =>
            isCurrent() && identical(fence, database.networkFenceToken),
      );
    } finally {
      _busy = false;
      _activeDatabases.remove(database);
    }
  }

  static String phone(String raw) {
    if (raw.length > 32 || !RegExp(r'^\+?[0-9 ()-]+$').hasMatch(raw.trim())) {
      identityFail('registration_phone_invalid');
    }
    var value = raw.trim().replaceAll(RegExp(r'[ ()-]'), '');
    if (value.startsWith('00')) value = '+${value.substring(2)}';
    if (!RegExp(r'^\+?[0-9]{7,15}$').hasMatch(value) ||
        value.startsWith('+0')) {
      identityFail('registration_phone_invalid');
    }
    return value;
  }

  static String recoveryHash(String account, String code) =>
      identityDigest(['identity-recovery-v1', account, code]);
  String binding(Map<String, dynamic> record) => identityDigest(record);
  Future<void> _trusted(Map<String, dynamic> record) async {
    final pin = await trust.read(record['account'] as String);
    check();
    if (pin == null || !identityEqual(pin, binding(record))) {
      identityFail('device_identity_binding_changed');
    }
  }

  Map<String, dynamic> _record(String account) {
    check();
    final record = store.get('device_identity_v1', account);
    if (record == null ||
        record['account'] != account ||
        record['version'] != 1 ||
        record['key_id'] is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(record['key_id'] as String) ||
        ![
          null,
          'native-hardware',
          'webauthn-uv',
        ].contains(record['credential_kind']) ||
        record['public_key'] is! String ||
        record['revision'] is! int ||
        record['recovery_hash'] is! String) {
      identityFail();
    }
    identityPublicKey(record['public_key'] as String);
    return record;
  }

  SessionUser _user(String account) {
    final row = store.get('session_user', account);
    if (row == null ||
        row['id'] != account ||
        row['login_identifier'] != account ||
        row['credential_mode'] != 'device-key-v1' ||
        row['is_local_admin'] != false ||
        row['local_only'] != true ||
        row['is_guest'] != false ||
        row['is_active'] != true ||
        !DeviceCustomerScopes.valid(row['companyRoles'])) {
      identityFail('device_identity_profile_changed');
    }
    return SessionUser.fromJson(row);
  }

  Future<String> _proof(Map<String, dynamic> record, String action) async {
    final challenge = jsonEncode({
      'protocol': 'device-identity-challenge-v1',
      'account': record['account'],
      'key_id': record['key_id'],
      'revision': record['revision'],
      'action': action,
      'nonce': identityRandom(),
      'expires_at': now().toUtc().millisecondsSinceEpoch + 120000,
    });
    final deadline = now().add(const Duration(minutes: 2));
    final signature = await keys.sign(
      record['key_id'] as String,
      record['public_key'] as String,
      challenge,
    );
    check();
    if ((record['credential_kind'] == 'webauthn-uv') !=
            signature.startsWith('WA1.') ||
        !now().isBefore(deadline) ||
        !identityVerify(record['public_key'] as String, challenge, signature)) {
      identityFail('device_identity_signature_invalid');
    }
    return identityDigest([challenge, signature]);
  }

  void _audit(String account, String action, String proof) {
    final id = identityRandom();
    store.put(
      type: 'identity_device_audit_v1',
      id: id,
      payload: {
        'id': id,
        'account': account,
        'action': action,
        'proof_digest': proof,
        'at': now().toUtc().toIso8601String(),
      },
    );
    final saved = store.get('identity_device_audit_v1', id);
    if (saved == null ||
        saved['account'] != account ||
        saved['action'] != action ||
        saved['proof_digest'] != proof) {
      identityFail('device_identity_audit_not_persisted');
    }
  }

  Future<void> _advance(
    Map<String, dynamic> old,
    Map<String, dynamic> next,
    String action,
    String proof,
  ) async {
    final account = old['account'] as String;
    check();
    database.transaction(() {
      if (binding(_record(account)) != binding(old) ||
          store.get('device_identity_pending_v1', account) != null) {
        identityFail('device_identity_binding_changed');
      }
      store.put(
        type: 'device_identity_pending_v1',
        id: account,
        payload: {
          'old_binding': binding(old),
          'next': next,
          'action': action,
          'proof': proof,
        },
      );
      _audit(account, 'prepare-$action', proof);
    });
    await _trusted(old);
    await trust.write(account, binding(next));
    check();
    await _resume(account);
  }

  Future<void> _resume(String account) async {
    final pending = store.get('device_identity_pending_v1', account);
    if (pending == null) return;
    final old = _record(account);
    final raw = pending['next'];
    if (raw is! Map ||
        pending['old_binding'] != binding(old) ||
        !['recover', 'revoke', 'rotate_recovery'].contains(pending['action']) ||
        pending['proof'] is! String) {
      identityFail();
    }
    final next = raw.cast<String, dynamic>();
    if (next['account'] != account ||
        next['revision'] != (old['revision'] as int) + 1 ||
        next['public_key'] is! String ||
        next['recovery_hash'] is! String ||
        (pending['action'] == 'revoke' && next['state'] != 'revoked') ||
        (['recover', 'rotate_recovery'].contains(pending['action']) &&
            next['state'] != 'active')) {
      identityFail();
    }
    identityPublicKey(next['public_key'] as String);
    final pin = await trust.read(account);
    check();
    final committed = pin != null && identityEqual(pin, binding(next));
    if (!committed && (pin == null || !identityEqual(pin, binding(old)))) {
      identityFail('device_identity_binding_changed');
    }
    database.transaction(() {
      check();
      if (binding(_record(account)) != binding(old) ||
          identityDigest(
                store.get('device_identity_pending_v1', account) ?? {},
              ) !=
              identityDigest(pending)) {
        identityFail();
      }
      if (committed) {
        store.put(type: 'device_identity_v1', id: account, payload: next);
        if (binding(_record(account)) != binding(next)) {
          identityFail('device_identity_record_not_persisted');
        }
      }
      _audit(
        account,
        committed ? pending['action'] as String : 'abort-${pending['action']}',
        pending['proof'] as String,
      );
      database.deleteEntity('device_identity_pending_v1', account);
    });
  }

  Future<IdentityEnrollment> enroll({
    required String name,
    required String contact,
    bool allowDuplicateContact = false,
    String accountKind = 'customer',
    Future<void> Function(String, String)? persistRecovery,
    Future<void> Function()? beforeCommit,
    void Function(String)? commitSession,
  }) => _run(() async {
    if (!['customer', 'merchant'].contains(accountKind)) identityFail();
    final label = name.trim();
    if (label.length < 2 ||
        label.length > 120 ||
        RegExp(r'[\x00-\x1f\x7f]').hasMatch(label)) {
      identityFail('registration_name_invalid');
    }
    final number = DeviceIdentityLookup.contact(contact);
    final isEmail = number.contains('@');
    void duplicate() {
      if (!allowDuplicateContact &&
          store
              .list('session_user')
              .any((r) => r[isEmail ? 'email' : 'phone'] == number)) {
        identityFail('duplicate_contact_confirmation_required');
      }
    }

    duplicate();
    final account = 'local-account:${identityRandom()}',
        keyId = identityRandom();
    IdentityDeviceKey? key;
    var published = false;
    try {
      key = await keys.create(keyId);
      check();
      if (key.id != keyId || !key.supportedUserVerification) {
        identityFail('device_identity_hardware_required');
      }
      identityPublicKey(key.publicKey);
      final recovery = 'R1-${identityRandom()}';
      final record = <String, dynamic>{
        'version': 1,
        'account': account,
        'key_id': keyId,
        'public_key': key.publicKey,
        'credential_kind': key.kind,
        'revision': 1,
        'state': 'active',
        'recovery_hash': recoveryHash(account, recovery),
      };
      final proof = await _proof(record, 'enroll');
      if (await trust.read(account) != null) {
        identityFail('device_identity_existing_binding');
      }
      check();
      duplicate();
      await trust.write(account, binding(record));
      check();
      await _trusted(record);
      final profile = <String, dynamic>{
        'id': account,
        'email': isEmail ? number : '',
        'display_name': label,
        'phone': isEmail ? null : number,
        'login_identifier': account,
        'login_phone': null,
        'credential_mode': 'device-key-v1',
        'is_local_admin': false,
        'is_guest': false,
        'is_active': true,
        'local_only': true,
        'companyRoles': DeviceCustomerScopes.forLocalStores(store),
        'requested_account_kind': accountKind,
        'account_kind_status': accountKind == 'merchant'
            ? 'pending_review'
            : 'customer',
        'phone_ownership_verified': false,
        'email_ownership_verified': false,
      };
      if (persistRecovery != null) {
        await persistRecovery(account, recovery);
        check();
      }
      if (beforeCommit != null) await beforeCommit();
      database.transaction(() {
        check();
        duplicate();
        store.put(type: 'session_user', id: account, payload: profile);
        store.put(type: 'device_identity_v1', id: account, payload: record);
        if (binding(_record(account)) != binding(record) ||
            _user(account).id != account) {
          identityFail('device_identity_record_not_persisted');
        }
        _audit(account, 'enroll', proof);
        commitSession?.call(account);
      });
      published = true;
      return IdentityEnrollment(_user(account), recovery);
    } finally {
      if (!published && key != null) {
        try {
          await keys.delete(keyId);
        } catch (_) {
          /* unreferenced key cannot log in */
        }
      }
    }
  });
  Future<SessionUser> authenticate(String account) => _run(() async {
    await _resume(account);
    final record = _record(account);
    if (record['state'] != 'active') identityFail('device_identity_revoked');
    await _trusted(record);
    _user(account);
    final proof = await _proof(record, 'login');
    await _trusted(record);
    if (binding(_record(account)) != binding(record)) {
      identityFail('device_identity_binding_changed');
    }
    final user = _user(account);
    database.transaction(() {
      check();
      _audit(account, 'login', proof);
    });
    return user;
  });
  Future<void> revoke(String account) => _run(() async {
    await _resume(account);
    final record = _record(account);
    await _trusted(record);
    if (record['state'] != 'active') identityFail('device_identity_revoked');
    final proof = await _proof(record, 'revoke');
    await _trusted(record);
    final next = {
      ...record,
      'state': 'revoked',
      'revision': (record['revision'] as int) + 1,
    };
    await _advance(record, next, 'revoke', proof);
    // Key deletion is cleanup only; trusted revoked binding already denies use.
    try {
      await keys.delete(record['key_id'] as String);
    } catch (_) {
      /* revoked */
    }
  });

  /// A user who lost the result acknowledgment can get a fresh recovery code
  /// with their still-valid biometric key; never reveal an old stored secret.
  Future<IdentityEnrollment> rotateRecovery(String account) => _run(() async {
    await _resume(account);
    final record = _record(account);
    await _trusted(record);
    _user(account);
    if (record['state'] != 'active') identityFail('device_identity_revoked');
    final proof = await _proof(record, 'rotate_recovery');
    await _trusted(record);
    final code = 'R1-${identityRandom()}';
    final next = {
      ...record,
      'revision': (record['revision'] as int) + 1,
      'recovery_hash': recoveryHash(account, code),
    };
    await _advance(record, next, 'rotate_recovery', proof);
    return IdentityEnrollment(_user(account), code);
  });
}

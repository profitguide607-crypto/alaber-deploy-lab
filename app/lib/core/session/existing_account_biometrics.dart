part of 'device_identity_service.dart';

/// Optional native biometric factor for an EXISTING local owner. Never creates
/// an owner, changes roles, accepts a remote profile or replaces the password.
extension ExistingAccountBiometrics on DeviceIdentityService {
  Map<String, dynamic> _existingOwner(String id) {
    check();
    final row = store.get('session_user', id);
    if (row == null || row['id'] != id) identityFail('local_user_not_found');
    final user = SessionUser.fromJson(row);
    if (!user.isActive ||
        !user.isLocalOnly ||
        user.isGuest ||
        user.mustChangePassword ||
        row['credential_mode'] == 'device-key-v1') {
      identityFail('owner_biometric_not_allowed');
    }
    return row;
  }

  static String credentialKey(Map<String, dynamic> row) =>
      (row['local_credential_id'] ??
              row['identifier'] ??
              row['login_identifier'] ??
              row['email'])
          .toString();

  Future<void> enableOwnerBiometric(
    String id,
    String password,
    LocalAuthService auth,
  ) => _run(() async {
    final row = _existingOwner(id);
    final snapshot = identityDigest(row);
    final previous = store.get('existing_owner_biometric_v1', id);
    final previousBinding = binding(previous ?? {});
    void current() {
      check();
      if (identityDigest(_existingOwner(id)) != snapshot ||
          binding(store.get('existing_owner_biometric_v1', id) ?? {}) !=
              previousBinding) {
        identityFail('device_identity_profile_changed');
      }
    }

    final credential = credentialKey(row);
    final verifier = await auth.credentialForBinding(
      credential,
      password,
      isCurrent: () {
        current();
        return true;
      },
    );
    current();
    if (verifier == null) identityFail('invalid_credentials');
    final anchor =
        'local-account:${identityDigest(['existing-owner-biometric-v1', id])}';
    final previousPin = await trust.read(anchor);
    current();
    final keyId = identityRandom();
    String? candidatePin;
    var published = false;
    try {
      final key = await keys.create(keyId);
      current();
      if (key.id != keyId ||
          key.kind != 'native-hardware' ||
          !key.hardwareBacked ||
          !key.supportedUserVerification) {
        identityFail('device_identity_hardware_required');
      }
      final record = <String, dynamic>{
        'version': 1,
        'owner_id': id,
        'account': anchor,
        'key_id': keyId,
        'public_key': key.publicKey,
        'credential_kind': key.kind,
        'profile_digest': snapshot,
        'credential_key': credential,
        'verifier_digest': identityDigest(verifier),
        'revision': 1,
        'state': 'active',
      };
      final proof = await _proof(record, 'enroll');
      current();
      // Recheck the verifier after the OS prompt too; changing a password or
      // replacing its stored verifier must invalidate in-flight enrollment.
      final unchanged = await auth.credentialForBinding(
        credential,
        password,
        isCurrent: () {
          current();
          return true;
        },
      );
      if (unchanged == null || !identityEqual(unchanged, verifier)) {
        identityFail('device_identity_profile_changed');
      }
      candidatePin = binding(record);
      await trust.write(anchor, candidatePin);
      current();
      if (!identityEqual(await trust.read(anchor) ?? '', binding(record))) {
        identityFail('device_identity_binding_changed');
      }
      current();
      database.transaction(() {
        current();
        store.put(type: 'existing_owner_biometric_v1', id: id, payload: record);
        if (binding(store.get('existing_owner_biometric_v1', id) ?? {}) !=
            binding(record)) {
          identityFail('device_identity_record_not_persisted');
        }
        _audit(id, 'enable-owner-biometric', proof);
      });
      published = true;
      // Delete only the superseded key after its replacement has committed.
      final oldKey = previous?['key_id'];
      if (oldKey is String && oldKey != keyId) {
        try {
          await keys.delete(oldKey);
        } catch (_) {
          /* pin denies old key */
        }
      }
    } finally {
      if (!published) {
        // Restore only our uncommitted pin, never another session's binding.
        // A failed secure-store rollback stays fail-closed; password remains.
        if (candidatePin != null) {
          try {
            current();
            if (identityEqual(await trust.read(anchor) ?? '', candidatePin)) {
              current();
              await trust.write(anchor, previousPin ?? '');
            }
          } catch (_) {
            /* password re-enrollment is the safe recovery */
          }
        }
        try {
          await keys.delete(keyId);
        } catch (_) {
          /* unreferenced */
        }
      }
    }
  });

  Future<SessionUser> authenticateOwnerBiometric(
    String id,
    LocalCredentialStorage vault,
  ) => _run(() async {
    final row = _existingOwner(id);
    final record = store.get('existing_owner_biometric_v1', id);
    final anchor =
        'local-account:${identityDigest(['existing-owner-biometric-v1', id])}';
    if (record == null ||
        record['version'] != 1 ||
        record['owner_id'] != id ||
        record['account'] != anchor ||
        record['state'] != 'active' ||
        record['credential_kind'] != 'native-hardware' ||
        record['profile_digest'] != identityDigest(row) ||
        record['credential_key'] != credentialKey(row)) {
      identityFail();
    }
    final snapshot = binding(record);
    Future<void> validate() async {
      check();
      if (binding(store.get('existing_owner_biometric_v1', id) ?? {}) !=
              snapshot ||
          identityDigest(_existingOwner(id)) != record['profile_digest']) {
        identityFail();
      }
      if (!identityEqual(await trust.read(anchor) ?? '', snapshot)) {
        identityFail();
      }
      check();
      final verifier = await vault.readLocalCredential(
        record['credential_key'] as String,
      );
      check();
      if (verifier == null ||
          identityDigest(verifier) != record['verifier_digest']) {
        identityFail();
      }
      if (identityDigest(_existingOwner(id)) != record['profile_digest'] ||
          binding(store.get('existing_owner_biometric_v1', id) ?? {}) !=
              snapshot) {
        identityFail();
      }
    }

    await validate();
    final proof = await _proof(record, 'login');
    await validate();
    _audit(id, 'owner-biometric-login', proof);
    return SessionUser.fromJson(row);
  });

  /// Optional fingerprint for a customer or merchant. It binds to the verifier
  /// already stored for the password: no password prompt, and the password is
  /// never replaced, cleared or invalidated by enabling or disabling it.
  Future<void> enableAccountBiometric(
    String id,
    LocalCredentialStorage vault,
  ) => _run(() async {
    final row = _existingOwner(id);
    final credential = credentialKey(row);
    final verifier = await vault.readLocalCredential(credential);
    check();
    if (verifier == null) identityFail('offline_credentials_not_available');
    final anchor =
        'local-account:${identityDigest(['existing-owner-biometric-v1', id])}';
    final previous = store.get('existing_owner_biometric_v1', id);
    final keyId = identityRandom();
    final key = await keys.create(keyId);
    check();
    if (key.id != keyId ||
        key.kind != 'native-hardware' ||
        !key.hardwareBacked ||
        !key.supportedUserVerification) {
      identityFail('device_identity_hardware_required');
    }
    final record = <String, dynamic>{
      'version': 1,
      'owner_id': id,
      'account': anchor,
      'key_id': keyId,
      'public_key': key.publicKey,
      'credential_kind': key.kind,
      'profile_digest': identityDigest(row),
      'credential_key': credential,
      'verifier_digest': identityDigest(verifier),
      'revision': 1,
      'state': 'active',
    };
    final proof = await _proof(record, 'enroll');
    await trust.write(anchor, binding(record));
    check();
    database.transaction(() {
      store.put(type: 'existing_owner_biometric_v1', id: id, payload: record);
      _audit(id, 'enable-account-biometric', proof);
    });
    final oldKey = previous?['key_id'];
    if (oldKey is String && oldKey.isNotEmpty && oldKey != keyId) {
      try {
        await keys.delete(oldKey);
      } catch (_) {
        /* the pin denies the superseded key */
      }
    }
  });

  /// Turning fingerprint off never touches the password: only the biometric
  /// record state changes, so password sign-in keeps working.
  Future<void> disableAccountBiometric(String id) => _run(() async {
    final row = _existingOwner(id);
    final previous = store.get('existing_owner_biometric_v1', id);
    final oldKey = previous?['key_id'];
    database.transaction(() {
      store.put(
        type: 'existing_owner_biometric_v1',
        id: id,
        payload: {
          ...?previous,
          'version': 1,
          'owner_id': id,
          'state': 'disabled',
          'profile_digest': identityDigest(row),
          'revision': 1,
        },
      );
      _audit(id, 'disable-account-biometric', identityDigest([id, 'disabled']));
    });
    if (oldKey is String && oldKey.isNotEmpty) {
      try {
        await keys.delete(oldKey);
      } catch (_) {
        /* state already blocks the record */
      }
    }
  });
}

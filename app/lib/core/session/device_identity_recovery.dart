part of 'device_identity_service.dart';

extension DeviceIdentityRecovery on DeviceIdentityService {
  Future<IdentityEnrollment> recover(
    String account,
    String code, {
    bool activeOnly = false,
    Future<void> Function(String, String)? persistRecovery,
  }) => _run(() async {
    if (!RegExp(r'^R1-[a-f0-9]{64}$').hasMatch(code)) {
      identityFail('recovery_code_invalid');
    }
    await _resume(account);
    final record = _record(account);
    if (activeOnly && record['state'] != 'active') {
      identityFail('device_identity_revoked');
    }
    await _trusted(record);
    _user(account);
    if (!identityEqual(
      record['recovery_hash'] as String,
      DeviceIdentityService.recoveryHash(account, code),
    )) {
      identityFail('recovery_code_invalid');
    }
    final newId = identityRandom();
    IdentityDeviceKey? key;
    var published = false;
    var retainForRecovery = false;
    try {
      key = await keys.create(newId);
      check();
      if (key.id != newId || !key.supportedUserVerification) {
        identityFail('device_identity_hardware_required');
      }
      final recovery = 'R1-${identityRandom()}';
      final next = {
        ...record,
        'key_id': newId,
        'public_key': key.publicKey,
        'credential_kind': key.kind,
        'state': 'active',
        'revision': (record['revision'] as int) + 1,
        'recovery_hash': DeviceIdentityService.recoveryHash(account, recovery),
      };
      final proof = await _proof(next, 'recover');
      await _trusted(record);
      if (persistRecovery != null) {
        await persistRecovery(account, recovery);
        check();
        await _trusted(record);
      }
      retainForRecovery = true;
      await _advance(record, next, 'recover', proof);
      published = true;
      try {
        await keys.delete(record['key_id'] as String);
      } catch (_) {
        /* old pin no longer accepted */
      }
      return IdentityEnrollment(_user(account), recovery);
    } finally {
      if (!published && !retainForRecovery && key != null) {
        try {
          await keys.delete(newId);
        } catch (_) {
          /* unreferenced */
        }
      }
    }
  });
}

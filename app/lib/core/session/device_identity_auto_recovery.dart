part of 'device_identity_service.dart';

extension StoredDeviceRecovery on DeviceIdentityService {
  static String _primary(String id) => 'identity-recovery-v1:$id';
  static String _journal(String id) => 'identity-recovery-candidates-v1:$id';

  Future<List<String>> _savedCodes(
    String account,
    LocalCredentialStorage vault,
  ) async {
    final primary = await vault.readLocalCredential(_primary(account));
    check();
    final journal = await vault.readLocalCredential(_journal(account));
    check();
    final codes = <String>[];
    if (primary != null && RegExp(r'^R1-[a-f0-9]{64}$').hasMatch(primary)) {
      codes.add(primary);
    }
    if (journal != null) {
      final value = jsonDecode(journal);
      if (value is! List ||
          value.length > 3 ||
          value.any(
            (v) => v is! String || !RegExp(r'^R1-[a-f0-9]{64}$').hasMatch(v),
          )) {
        identityFail('device_identity_recovery_store_invalid');
      }
      codes.addAll(value.cast<String>());
    }
    return codes.toSet().toList();
  }

  /// A native-key failure alone never authenticates. Repair additionally needs
  /// an independently pinned active identity, its same-device secure secret,
  /// and a fresh platform-verified signature by the replacement hardware key.
  /// Never run for revoked identities, browser assertions or user cancellation.
  Future<SessionUser> authenticateWithStoredRecovery(
    String account,
    LocalCredentialStorage? vault,
  ) async {
    try {
      return await authenticate(account);
    } on IdentityKeyUnavailable {
      check();
      if (vault == null) rethrow;
      final record = _record(account);
      if (record['state'] != 'active' ||
          ![null, 'native-hardware'].contains(record['credential_kind'])) {
        identityFail('device_identity_recovery_not_allowed');
      }
      await _trusted(record);
      _user(account);
      final saved = await _savedCodes(account, vault);
      if (binding(_record(account)) != binding(record)) identityFail();
      final matched = saved
          .where(
            (code) => identityEqual(
              record['recovery_hash'] as String,
              DeviceIdentityService.recoveryHash(account, code),
            ),
          )
          .toList();
      if (matched.length != 1) {
        identityFail('device_identity_recovery_unavailable');
      }
      final recovered = await recover(
        account,
        matched.single,
        activeOnly: true,
        persistRecovery: (id, nextCode) async {
          check();
          // Journal both sides before the trust pin/SQLite advance. A crash can
          // leave either binding authoritative without losing its secret.
          final value = jsonEncode([matched.single, nextCode]);
          await vault.writeLocalCredential(_journal(id), value);
          check();
          if (await vault.readLocalCredential(_journal(id)) != value) {
            identityFail('device_identity_recovery_not_saved');
          }
          check();
        },
      );
      check();
      final next = _record(account);
      await _trusted(next);
      if (next['state'] != 'active' ||
          !identityEqual(
            next['recovery_hash'] as String,
            DeviceIdentityService.recoveryHash(account, recovered.recoveryCode),
          )) {
        identityFail();
      }
      await vault.writeLocalCredential(
        _primary(account),
        recovered.recoveryCode,
      );
      check();
      if (await vault.readLocalCredential(_primary(account)) !=
          recovered.recoveryCode) {
        identityFail('device_identity_recovery_not_saved');
      }
      check();
      if (binding(_record(account)) != binding(next)) identityFail();
      return _user(account);
    }
  }
}

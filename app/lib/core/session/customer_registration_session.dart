part of 'session_providers.dart';

mixin CustomerRegistrationSessionActions
    on AsyncNotifier<SessionUser?>, DeviceIdentitySessionActions {
  SessionStorage get _storage;

  /// Enrollment itself proves possession and user verification. Do not ask for
  /// a second biometric prompt or a recovery-code acknowledgement afterwards.
  Future<void> registerCustomer({
    required String name,
    required String contact,
    String? password,
    bool biometric = true,
    bool remember = true,
    String accountKind = 'customer',
  }) => _deviceWork((service) async {
    final auth = ref.read(localAuthServiceProvider);
    // Do not publish an account until secure session preparation succeeds.
    Future<void> prepareSession() async {
      await ref.read(maintenanceNetworkGateProvider).waitUntilAuthIdle();
      service.check();
      await _storage.clear();
      service.check();
    }

    void commitSession(String id) {
      final marker = remember ? id : '';
      service.database.setSyncMetadata('local_session_user_id', marker);
      if (service.database.syncMetadata('local_session_user_id') != marker) {
        throw StateError('registration_session_not_persisted');
      }
    }

    late final SessionUser user;
    if (biometric) {
      final storage = ref.read(sessionStorageProvider);
      if (storage is! LocalCredentialStorage) {
        throw StateError('secure_storage_unavailable');
      }
      final vault = storage as LocalCredentialStorage;
      final enrolled = await service.enroll(
        name: name,
        contact: contact,
        accountKind: accountKind,
        beforeCommit: prepareSession,
        commitSession: commitSession,
        persistRecovery: (account, code) async {
          service.check();
          final key = 'identity-recovery-v1:$account';
          await vault.writeLocalCredential(key, code);
          service.check();
          if (await vault.readLocalCredential(key) != code) {
            throw StateError('secure_storage_unavailable');
          }
          service.check();
        },
      );
      user = enrolled.user;
    } else {
      user = await service.enrollPasswordCustomer(
        name: name,
        contact: contact,
        password: password ?? '',
        accountKind: accountKind,
        beforeCommit: prepareSession,
        commitSession: commitSession,
        stage: (id, value, check) =>
            auth.stagePassword(id, value, assertCurrent: check),
      );
    }
    service.check();
    ref.read(selectedCompanyProvider.notifier).select(null);
    ref.read(selectedWarehouseProvider.notifier).select(null);
    _rememberedDeviceContact = remember
        ? (user.email.isNotEmpty ? user.email : user.phone)
        : null;
    state = AsyncData(user);
  });
}

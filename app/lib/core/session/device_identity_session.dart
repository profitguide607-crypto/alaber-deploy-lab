part of 'session_providers.dart';

final identityDeviceKeysProvider = Provider<IdentityDeviceKeys>(
  (_) => createIdentityDeviceKeys(),
);
final identityTrustStoreProvider = Provider<IdentityTrustStore>(
  (_) => const SecureIdentityTrustStore(),
);

mixin DeviceIdentitySessionActions on AsyncNotifier<SessionUser?> {
  String? _rememberedDeviceContact;
  String? get rememberedDeviceContact => _rememberedDeviceContact;

  /// مطابقة هوية الحساب نفسه لا هوية كائن الحالة: إعادة بناء موفّر الجلسة
  /// بنفس المستخدم (مثلاً بعد استعادة نسخة احتياطية أو انقضاء انتظار
  /// تهيئة الشركات) ليست «تغيّر حساب» ولا ينبغي أن تُفشل العملية.
  static bool _sameActorOf(
    AsyncValue<SessionUser?> current,
    SessionUser? before,
  ) {
    final now = current.asData?.value;
    return (now?.id ?? '') == (before?.id ?? '') &&
        (now?.isGuest ?? true) == (before?.isGuest ?? true);
  }

  Future<T> _deviceWork<T>(
    Future<T> Function(DeviceIdentityService) action, {
    bool signedOutOnly = true,
  }) async {
    final before = state;
    final actor = before.asData?.value;
    if (state.isLoading || (signedOutOnly && actor != null && !actor.isGuest)) {
      throw StateError('device_identity_sign_out_required');
    }
    // Finish the initial selection hydration before taking a scope snapshot.
    // A user-initiated company switch after this point still invalidates work.
    await ref.read(selectedCompanyProvider.notifier).waitUntilLoaded();
    if (!ref.mounted || !_sameActorOf(state, actor)) {
      throw StateError('device_identity_context_changed');
    }
    final selected = ref.read(selectedCompanyProvider);
    final db = await ref.read(localDatabaseProvider.future);
    if (!ref.mounted || !_sameActorOf(state, actor)) {
      throw StateError('device_identity_context_changed');
    }
    final fence = db.networkFenceToken;
    bool current() =>
        ref.mounted &&
        _sameActorOf(state, actor) &&
        identical(ref.read(localDatabaseProvider).asData?.value, db) &&
        identical(fence, db.networkFenceToken) &&
        ref.read(selectedCompanyProvider) == selected;
    final service = DeviceIdentityService(
      db,
      ref.read(identityDeviceKeysProvider),
      ref.read(identityTrustStoreProvider),
      current,
    );
    return action(service);
  }

  Future<IdentityEnrollment> enrollDeviceIdentity({
    required String name,
    required String contact,
    bool allowDuplicateContact = false,
    String accountKind = 'customer',
  }) => _deviceWork(
    (service) => service.enroll(
      name: name,
      contact: contact,
      allowDuplicateContact: allowDuplicateContact,
      accountKind: accountKind,
    ),
  );

  Future<List<LocalIdentityChoice>> findLocalDeviceIdentities(
    String identifier,
  ) => _deviceWork((service) async => service.findLocalIdentities(identifier));

  Future<void> enableOwnOwnerBiometric(String password) =>
      _deviceWork((service) async {
        final actor = state.asData?.value;
        if (actor == null ||
            !actor.isLocalOnly ||
            !actor.isWorkspaceOwner ||
            actor.isGuest ||
            actor.mustChangePassword ||
            actor.isCustomerAccount) {
          throw StateError('owner_biometric_not_allowed');
        }
        await service.enableOwnerBiometric(
          actor.id,
          password,
          ref.read(localAuthServiceProvider),
        );
      }, signedOutOnly: false);

  bool _isBiometricAccount(SessionUser? actor) =>
      actor != null &&
      actor.isActive &&
      actor.isLocalOnly &&
      !actor.isGuest &&
      !actor.mustChangePassword;

  /// Optional fingerprint for a signed-in customer or merchant. It binds to the
  /// verifier already stored for the password, so the password stays the
  /// default and is never replaced, re-asked or invalidated.
  /// True when the signed-in customer/merchant already has fingerprint on.
  Future<bool> accountBiometricEnabled() async {
    final actor = state.asData?.value;
    if (!_isBiometricAccount(actor)) return false;
    final db = await ref.read(localDatabaseProvider.future);
    final record = LocalEntityStore(db)
        .get('existing_owner_biometric_v1', actor!.id);
    return record != null && record['state'] == 'active';
  }

  Future<void> enableAccountBiometric() => _deviceWork((service) async {
    final actor = state.asData?.value;
    if (!_isBiometricAccount(actor)) {
      throw StateError('owner_biometric_not_allowed');
    }
    final storage = ref.read(sessionStorageProvider);
    if (storage is! LocalCredentialStorage) {
      throw StateError('device_identity_hardware_required');
    }
    await service.enableAccountBiometric(
      actor!.id,
      storage as LocalCredentialStorage,
    );
  }, signedOutOnly: false);

  Future<void> disableAccountBiometric() => _deviceWork((service) async {
    final actor = state.asData?.value;
    if (!_isBiometricAccount(actor)) {
      throw StateError('owner_biometric_not_allowed');
    }
    await service.disableAccountBiometric(actor!.id);
  }, signedOutOnly: false);

  Future<void> signInWithDeviceIdentity(
    String account, {
    bool remember = true,
    Future<bool?> Function()? choosePersistence,
  }) async {
    await _deviceWork((service) async {
      final storage = ref.read(sessionStorageProvider);
      final ownerBinding = LocalEntityStore(service.database)
          .get('existing_owner_biometric_v1', account);
      final user = ownerBinding != null && storage is LocalCredentialStorage
          ? await service.authenticateOwnerBiometric(
              account,
              storage as LocalCredentialStorage,
            )
          : await service.authenticateWithStoredRecovery(
              account,
              storage is LocalCredentialStorage
                  ? storage as LocalCredentialStorage
                  : null,
            );
      service.check();
      final store = LocalEntityStore(service.database);
      String snapshot() => jsonEncode([
        store.get('device_identity_v1', account),
        store.get('existing_owner_biometric_v1', account),
        store.get('session_user', account),
      ]);
      final verified = snapshot();
      final choice = choosePersistence == null
          ? remember
          : await choosePersistence();
      service.check();
      if (choice == null) return; // Closing the chooser never starts a session.
      if (snapshot() != verified) {
        throw StateError('device_identity_binding_changed');
      }
      // A local identity must not inherit a former user's remote bearer tokens.
      await ref.read(maintenanceNetworkGateProvider).waitUntilAuthIdle();
      service.check();
      await ref.read(sessionStorageProvider).clear();
      service.check();
      if (snapshot() != verified) {
        throw StateError('device_identity_binding_changed');
      }
      service.database.setSyncMetadata(
        'local_session_user_id',
        choice ? user.id : '',
      );
      ref.read(selectedCompanyProvider.notifier).select(null);
      ref.read(selectedWarehouseProvider.notifier).select(null);
      final contact = user.email.isNotEmpty ? user.email : user.phone;
      _rememberedDeviceContact = choice ? contact : null;
      state = AsyncData(user);
    });
  }

  Future<IdentityEnrollment> recoverDeviceIdentity(
    String account,
    String code,
  ) => _deviceWork((service) => service.recover(account, code));

  Future<String> rotateOwnRecoveryCode() async {
    final actor = state.asData?.value;
    if (actor == null || actor.isGuest) throw StateError('not_authenticated');
    return _deviceWork(
      (service) async => (await service.rotateRecovery(actor.id)).recoveryCode,
      signedOutOnly: false,
    );
  }

  Future<void> revokeOwnDeviceIdentity() async {
    final actor = state.asData?.value;
    if (actor == null || actor.isGuest) throw StateError('not_authenticated');
    await _deviceWork((service) async {
      await service.revoke(actor.id);
      service.check();
      service.database.setSyncMetadata('local_session_user_id', '');
      state = const AsyncData(null);
    }, signedOutOnly: false);
  }
}

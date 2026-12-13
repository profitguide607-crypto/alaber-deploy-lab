part of 'session_providers.dart';

mixin OnlineRegistrationSessionActions on AsyncNotifier<SessionUser?> {
  AuthRepository get _repository;
  SessionStorage get _storage;
  int _registrationGeneration = 0;
  Future<void> register({
    String email = '',
    required String displayName,
    required String password,
    String? phone,
    bool remember = true,
    bool allowOnline = false,
    bool allowDuplicateContact = false,
  }) async {
    if (state.isLoading ||
        (state.asData?.value != null && state.asData?.value?.isGuest != true)) {
      throw StateError('registration_sign_out_required');
    }
    if (!allowOnline || localOfflineReview) {
      throw StateError('registration_explicit_online_required');
    }
    final database = await ref.read(localDatabaseProvider.future);
    if (database.requiresRestoreReview || database.isMaintenanceActive) {
      throw StateError('registration_workspace_blocked');
    }
    final generation = ++_registrationGeneration;
    const attempt = AsyncLoading<SessionUser?>();
    final fence = database.networkFenceToken;
    bool current() =>
        ref.mounted &&
        generation == _registrationGeneration &&
        state.isLoading &&
        identical(database.networkFenceToken, fence) &&
        !database.isMaintenanceActive &&
        !database.requiresRestoreReview;
    state = attempt;
    SessionTokens? issued;
    final result = await AsyncValue.guard(() async {
      final user = await _repository.register(
        email: email,
        displayName: displayName,
        password: password,
        phone: phone,
        remember: remember,
        allowOfflineNetwork: allowOnline,
        allowDuplicateContact: allowDuplicateContact,
        isCurrent: current,
      );
      issued = await _storage.read();
      if (!current()) throw StateError('registration_context_changed');
      if (user.isLocalOnly ||
          user.isGuest ||
          user.isWorkspaceOwner ||
          user.companyRoles.isNotEmpty) {
        await _storage.clear();
        throw StateError('registration_unexpected_privileges');
      }
      LocalEntityStore(database).put(
        type: 'session_user',
        id: user.id,
        payload: {
          ...user.toJson(),
          'local_credential_id': user.loginIdentifier ?? email,
        },
      );
      if (remember) {
        await ref
            .read(localAuthServiceProvider)
            .rememberVerifiedPassword(user.loginIdentifier ?? email, password);
      }
      database.setSyncMetadata(
        'local_session_user_id',
        remember ? user.id : '',
      );
      if (!current()) throw StateError('registration_context_changed');
      ref.read(selectedCompanyProvider.notifier).select(null);
      ref.read(selectedWarehouseProvider.notifier).select(null);
      return user;
    });
    if (result.hasError && issued != null) {
      final token = await _storage.read();
      if (token?.authority == issued!.authority &&
          token?.accessToken == issued!.accessToken &&
          token?.refreshToken == issued!.refreshToken) {
        await _storage.clear();
      }
    }
    if (ref.mounted && generation == _registrationGeneration && state.isLoading) {
      state = result;
    }
  }
}

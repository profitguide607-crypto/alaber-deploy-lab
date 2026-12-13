import 'dart:convert';

import '../authorization/visitor_identity.dart';

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../networking/api_client.dart';
import '../networking/device_pairing.dart';
import '../networking/auth_interceptor.dart';
import '../networking/maintenance_network_gate.dart';
import 'session_storage.dart';
import 'device_identity_keys.dart';
import 'device_identity_platform.dart';
import 'device_identity_trust.dart';
import 'device_identity_service.dart';
import 'local_auth_service.dart';
import 'session_startup_progress.dart';
import '../../features/auth/auth_repository.dart';
import '../database/local_database.dart';
import '../database/local_entity_store.dart';
import '../local_offline/local_offline_config.dart';
import '../local_offline/local_offline_seed.dart';
import '../routing/app_preferences.dart';

part 'device_identity_session.dart';
part 'online_registration_session.dart';
part 'customer_registration_session.dart';

final sessionStorageProvider = Provider<SessionStorage>(
  (ref) => SecureSessionStorage(),
);

final localAuthServiceProvider = Provider<LocalAuthService>(
  (ref) => LocalAuthService(
    ref.watch(sessionStorageProvider) as LocalCredentialStorage,
  ),
);

final dioProvider = Provider<Dio>((ref) {
  final client = ApiClient(baseUrl: apiBaseUrl).dio;
  final gate = ref.read(maintenanceNetworkGateProvider);
  client.interceptors.add(gate.interceptor());
  client.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        final settings = ref.read(networkSettingsProvider);
        final db = ref.read(localDatabaseProvider).asData?.value;
        if (db?.isMaintenanceActive == true ||
            db?.requiresRestoreReview == true) {
          return handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
              error: 'Database maintenance or restore review pending',
            ),
          );
        }
        final explicitOnlineAuth =
            options.extra['allowExplicitOnlineAuth'] == true;
        final credentialAuthRoute =
            options.path.endsWith('/auth/login') ||
            options.path.endsWith('/auth/register');
        if (localOfflineReview ||
            (!settings.allowsNetwork && !explicitOnlineAuth) ||
            (credentialAuthRoute && !explicitOnlineAuth)) {
          return handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
              error: 'Offline mode disables all network requests',
            ),
          );
        }
        options.baseUrl = settings.effectiveApiBaseUrl;
        return handler.next(options);
      },
    ),
  );
  client.interceptors.add(PairedDeviceInterceptor(ref));
  client.interceptors.add(
    AuthInterceptor(
      dio: client,
      baseUrl: apiBaseUrl,
      baseUrlResolver: () =>
          ref.read(networkSettingsProvider).effectiveApiBaseUrl,
      storage: ref.watch(sessionStorageProvider),
      networkGate: gate,
      onSessionExpired: () => scheduleMicrotask(
        () => ref.read(sessionProvider.notifier).expireSession(),
      ),
    ),
  );
  return client;
});

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) =>
      AuthRepository(ref.watch(dioProvider), ref.watch(sessionStorageProvider)),
);

final activeSessionsProvider = FutureProvider<List<AuthSession>>((ref) async {
  final user = await ref.watch(sessionProvider.future);
  if (user == null ||
      user.isLocalOnly ||
      !ref.read(networkSettingsProvider).allowsNetwork) {
    return const <AuthSession>[];
  }
  return ref.read(authRepositoryProvider).sessions();
});

final sessionProvider = AsyncNotifierProvider<SessionController, SessionUser?>(
  SessionController.new,
);

class SessionController extends AsyncNotifier<SessionUser?>
    with
        DeviceIdentitySessionActions,
        OnlineRegistrationSessionActions,
        CustomerRegistrationSessionActions {
  @override
  AuthRepository get _repository => ref.read(authRepositoryProvider);
  @override
  SessionStorage get _storage => ref.read(sessionStorageProvider);

  @override
  Future<SessionUser?> build() async {
    final progress = ref.read(sessionStartupProgressProvider);
    await Future<void>.value();
    final generation = progress.begin(SessionStartupStep.networkSettings);
    try {
      final user = await _restoreLocalSession(progress, generation);
      progress.mark(generation, SessionStartupStep.ready);
      return user;
    } catch (_) {
      progress.mark(generation, SessionStartupStep.failed);
      rethrow;
    }
  }

  Future<SessionUser?> _restoreLocalSession(
    SessionStartupProgress progress,
    int generation,
  ) async {
    await ref.read(networkSettingsProvider.notifier).waitUntilLoaded();
    progress.mark(generation, SessionStartupStep.workspace);
    final database = await ref.read(localDatabaseProvider.future);
    // Initialize the local identity before any network path. This keeps a
    // new device usable offline and does not create business transactions.
    progress.mark(generation, SessionStartupStep.localIdentity);
    await seedLocalReviewDatabase(database, ref.read(localAuthServiceProvider));
    progress.mark(generation, SessionStartupStep.restoringSession);
    final local = LocalEntityStore(database);
    final cached = local.list('session_user');
    final activeId = database.syncMetadata('local_session_user_id');
    if (activeId != null && activeId.startsWith('guest:')) {
      final guest = VisitorIdentity(local).session();
      // A session reference cannot choose a different guest principal.
      return guest.id == activeId && guest.isActive ? guest : null;
    }
    // Never guess an identity from cached.first or from the presence of a token.
    // A stale token must not silently sign the visitor in as the seeded owner.
    final active = cached.where((item) => item['id']?.toString() == activeId);
    if (active.isNotEmpty && active.first['is_active'] != false) {
      // Device-bound accounts always require a fresh signed biometric challenge.
      final biometric = local.get('existing_owner_biometric_v1', activeId!);
      final biometricEnabled = biometric != null && biometric['state'] == 'active';
      if (biometricEnabled ||
          active.first['credential_mode'] == 'device-key-v1' ||
          active.first['id'].toString().startsWith('local-account:')) {
        final email = active.first['email'];
        final phone = active.first['phone'];
        _rememberedDeviceContact = email is String && email.isNotEmpty
            ? email
            : phone is String
            ? phone
            : null;
        return null;
      }
      if (active.first['id'].toString().startsWith('local-customer:') &&
          !validPasswordCustomer(active.first)) {
        return null;
      }
      final restored = SessionUser.fromJson(active.first);
      if (restored.isLocalOnly) {
        _selectSingleLocalCompany(database);
      } else {
        _clearUnownedCompany(restored);
      }
      return restored;
    }
    // No startup /auth/me request: the local database is the source of truth
    // for restoring the session. Online authentication is initiated only by
    // the explicit sign-in control on the sign-in screen.
    return null;
  }

  Future<void> signIn(
    String identifier,
    String password, {
    bool remember = true,
    bool allowOnline = true,
  }) async {
    if (state.isLoading) return;
    _rememberedDeviceContact = null;
    final progress = ref.read(sessionStartupProgressProvider);
    final generation = progress.begin(SessionStartupStep.verifyingCredentials);
    state = const AsyncLoading<SessionUser?>();
    final pending = state;
    final result = await AsyncValue.guard(() async {
      final database = await ref.read(localDatabaseProvider.future);
      try {
        final local = await _signInLocally(
          database,
          identifier,
          password,
          remember: remember,
        );
        _selectSingleLocalCompany(database);
        return local;
      } on StateError catch (error) {
        if (error.message != 'offline_credentials_not_available' ||
            !allowOnline ||
            localOfflineReview ||
            !ref.read(networkSettingsProvider).allowsNetwork) {
          rethrow;
        }
      }
      try {
        final user = await _repository.signIn(
          identifier,
          password,
          remember: remember,
          allowOfflineNetwork: true,
        );
        LocalEntityStore(database).put(
          type: 'session_user',
          id: user.id,
          payload: {...user.toJson(), 'local_credential_id': identifier},
        );
        if (remember) {
          await ref
              .read(localAuthServiceProvider)
              .rememberVerifiedPassword(identifier, password);
        }
        database.setSyncMetadata(
          'local_session_user_id',
          remember ? user.id : '',
        );
        _clearUnownedCompany(user);
        return user;
      } catch (error) {
        if (error is! DioException || error.response != null) rethrow;
        final local = await _signInLocally(
          database,
          identifier,
          password,
          remember: remember,
        );
        _selectSingleLocalCompany(database);
        return local;
      }
    });
    if (!ref.mounted || !identical(state, pending)) return;
    state = result;
    progress.mark(
      generation,
      state.hasError ? SessionStartupStep.failed : SessionStartupStep.ready,
    );
  }

  Future<void> enterGuest() async {
    final database = await ref.read(localDatabaseProvider.future);
    final guest = VisitorIdentity(LocalEntityStore(database)).session();
    if (!guest.isActive) throw StateError('guest_access_disabled');
    // No credential, no session_user insert, no shared customer/order identity.
    await _storage.clear();
    var company = ref.read(selectedCompanyProvider);
    if (!guest.companyRoles.containsKey(company)) {
      company = guest.companyRoles.keys.first;
    }
    ref.read(selectedCompanyProvider.notifier).select(company!);
    final warehouses = LocalEntityStore(database)
        .list('warehouse')
        .where(
          (row) => row['company_id'] == company && row['is_active'] != false,
        )
        .toList();
    final selectedWarehouse = ref.read(selectedWarehouseProvider);
    if (!warehouses.any((row) => row['id'] == selectedWarehouse)) {
      ref
          .read(selectedWarehouseProvider.notifier)
          .select(
            warehouses.isEmpty ? null : warehouses.first['id'].toString(),
          );
    }
    database.setSyncMetadata('local_session_user_id', guest.id);
    state = AsyncData(guest);
  }

  Future<void> signOut() async {
    _rememberedDeviceContact = null;
    await _repository.signOut();
    final database = await ref.read(localDatabaseProvider.future);
    database.setSyncMetadata('local_session_user_id', '');
    ref.read(selectedCompanyProvider.notifier).select(null);
    ref.read(selectedWarehouseProvider.notifier).select(null);
    state = const AsyncData(null);
  }

  Future<SessionUser> _signInLocally(
    LocalDatabase database,
    String identifier,
    String password, {
    required bool remember,
  }) async {
    final pending = state;
    final normalized = identifier.trim().toLowerCase();
    final user = LocalEntityStore(database).list('session_user').where((item) {
      final aliases = <String>{
        item['identifier']?.toString().trim().toLowerCase() ?? '',
        item['login_identifier']?.toString().trim().toLowerCase() ?? '',
        item['email']?.toString().trim().toLowerCase() ?? '',
      };
      final phone = normalizePhoneLoginIdentifier(identifier);
      return aliases.contains(normalized) ||
          (phone != null && item['login_phone'] == phone);
    });
    if (user.isEmpty) {
      throw StateError('offline_credentials_not_available');
    }
    if (user.length != 1) throw StateError('ambiguous_login_identifier');
    if (user.first['is_active'] == false) {
      throw StateError('account_inactive');
    }
    if (user.first['credential_mode'] == 'device-key-v1' ||
        user.first['id'].toString().startsWith('local-account:')) {
      throw StateError('device_authentication_required');
    }
    if (user.first['id'].toString().startsWith('local-customer:') &&
        !validPasswordCustomer(user.first)) {
      throw StateError('invalid_credentials');
    }
    final snapshot = jsonEncode(user.first);
    final key = user.first['local_credential_id']?.toString() ?? identifier;
    final fence = database.networkFenceToken;
    final auth = ref.read(localAuthServiceProvider);
    if (!await auth.hasCredential(key)) {
      throw StateError('offline_credentials_not_available');
    }
    if (!await auth.verify(key, password)) {
      throw StateError('invalid_credentials');
    }
    final fresh = LocalEntityStore(database)
        .get('session_user', user.first['id'].toString());
    if (!ref.mounted ||
        !identical(state, pending) ||
        database.isClosed ||
        database.isMaintenanceActive ||
        !identical(fence, database.networkFenceToken) ||
        !identical(ref.read(localDatabaseProvider).asData?.value, database) ||
        fresh == null ||
        jsonEncode(fresh) != snapshot ||
        fresh['is_active'] == false) {
      throw LocalWriteBlocked('local_login_context_changed');
    }
    await ref.read(maintenanceNetworkGateProvider).waitUntilAuthIdle();
    await _storage.clear();
    final afterClear = LocalEntityStore(database)
        .get('session_user', user.first['id'].toString());
    if (!ref.mounted ||
        !identical(state, pending) ||
        database.isClosed ||
        database.isMaintenanceActive ||
        !identical(fence, database.networkFenceToken) ||
        !identical(ref.read(localDatabaseProvider).asData?.value, database) ||
        afterClear == null ||
        jsonEncode(afterClear) != snapshot) {
      throw LocalWriteBlocked('local_login_context_changed');
    }
    database.setSyncMetadata(
      'local_session_user_id',
      remember ? user.first['id'].toString() : '',
    );
    return SessionUser.fromJson(user.first);
  }

  void _clearUnownedCompany(SessionUser user) {
    final selected = ref.read(selectedCompanyProvider);
    if (selected != null && !user.companyRoles.containsKey(selected)) {
      ref.read(selectedCompanyProvider.notifier).select(null);
      ref.read(selectedWarehouseProvider.notifier).select(null);
    }
  }

  void _selectSingleLocalCompany(LocalDatabase database) {
    final companies = LocalEntityStore(database)
        .list('company')
        .where((row) => row['is_active'] != false && row['is_active'] != 0)
        .map((row) => row['id']?.toString())
        .whereType<String>()
        .toSet();
    if (companies.length == 1) {
      ref.read(selectedCompanyProvider.notifier).select(companies.single);
    }
  }

  Future<void> changePassword({
    String? currentPassword,
    required String newPassword,
  }) async {
    final current = state.asData?.value;
    if (current == null) throw StateError('not_authenticated');
    state = await AsyncValue.guard(() async {
      if (current.isLocalOnly) {
        return _changeLocalPassword(current, newPassword);
      }
      if (currentPassword == null || currentPassword.isEmpty) {
        throw StateError('current_password_required');
      }
      await _repository.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
      return current;
    });
  }

  /// Compatibility entry point for the forced local-admin password flow.
  /// Cloud accounts must use [changePassword], which calls the server API.
  Future<void> changeLocalPassword(String newPassword) async {
    final current = state.asData?.value;
    if (current == null) throw StateError('not_authenticated');
    if (!current.isLocalOnly) throw StateError('cloud_password_requires_api');
    await changePassword(newPassword: newPassword);
  }

  Future<SessionUser> _changeLocalPassword(
    SessionUser current,
    String newPassword,
  ) async {
    if (newPassword.length < 8) throw StateError('password_too_short');
    final database = await ref.read(localDatabaseProvider.future);
    final fence = database.networkFenceToken;
    final local = LocalEntityStore(database);
    final before = local.get('session_user', current.id);
    if (before == null) throw StateError('local_user_not_found');
    if (before['credential_mode'] == 'device-key-v1' ||
        current.id.startsWith('local-account:')) {
      throw StateError('device_authentication_required');
    }
    final snapshot = jsonEncode(before);
    void assertCurrent() {
      if (!ref.mounted ||
          !identical(state.asData?.value, current) ||
          !identical(ref.read(localDatabaseProvider).asData?.value, database) ||
          database.isClosed ||
          database.isMaintenanceActive ||
          !identical(fence, database.networkFenceToken) ||
          jsonEncode(local.get('session_user', current.id)) != snapshot) {
        throw LocalWriteBlocked('local_password_context_changed');
      }
    }

    final key = await ref
        .read(localAuthServiceProvider)
        .stagePassword(current.id, newPassword, assertCurrent: assertCurrent);
    assertCurrent();
    final payload = {
      ...before,
      'must_change_password': false,
      'local_credential_id': key,
    };
    database.transaction(
      () => local.put(type: 'session_user', id: current.id, payload: payload),
    );
    return SessionUser.fromJson(payload);
  }

  void expireSession() => state = const AsyncData(null);
}

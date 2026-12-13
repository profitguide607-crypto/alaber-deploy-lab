import 'dart:typed_data';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/local_offline/local_offline_seed.dart';
import 'package:app/core/networking/api_client.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/local_auth_service.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/core/session/session_storage.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

class _OfflineSettings extends NetworkSettingsController {
  @override
  NetworkSettings build() => const NetworkSettings.defaults();
  @override
  Future<void> waitUntilLoaded() async {}
}

class _MemoryAuthStorage implements SessionStorage, LocalCredentialStorage {
  SessionTokens? tokens;
  final Map<String, String> credentials = {};
  @override
  Future<void> clear() async => tokens = null;
  @override
  Future<SessionTokens?> read() async => tokens;
  @override
  Future<void> write(SessionTokens value, {bool? persist}) async =>
      tokens = value;
  @override
  Future<String?> readLocalCredential(String identifier) async =>
      credentials[identifier.trim().toLowerCase()];
  @override
  Future<void> writeLocalCredential(String identifier, String encoded) async =>
      credentials[identifier.trim().toLowerCase()] = encoded;
}

class _NoNetworkAdapter implements HttpClientAdapter {
  int calls = 0;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    throw StateError('Network must not be reached in offline mode');
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final matchingPrincipal in [true, false]) {
    test(
      'guest restore requires exact principal match $matchingPrincipal',
      () async {
        final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
        addTearDown(database.close);
        final principal = database.visitorPrincipalId();
        database.setSyncMetadata(
          'local_session_user_id',
          matchingPrincipal ? principal : 'guest:unrelated-workspace',
        );
        final storage = _MemoryAuthStorage();
        final adapter = _NoNetworkAdapter();
        final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
          ..httpClientAdapter = adapter;
        final container = ProviderContainer(
          overrides: [
            networkSettingsProvider.overrideWith(_OfflineSettings.new),
            localDatabaseProvider.overrideWith((ref) async => database),
            sessionStorageProvider.overrideWithValue(storage),
            authRepositoryProvider.overrideWithValue(
              AuthRepository(dio, storage),
            ),
          ],
        );
        addTearDown(container.dispose);
        final user = await container.read(sessionProvider.future);
        if (matchingPrincipal) {
          expect(user?.id, principal);
          expect(user?.isGuest, true);
          expect(user?.isLocalAdmin, false);
        } else {
          expect(user, isNull);
        }
        expect(database.visitorPrincipalId(), principal);
        expect(adapter.calls, 0);
      },
    );
  }

  test(
    'stale cloud tokens never select the first cached local admin implicitly',
    () async {
      final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      addTearDown(database.close);
      final storage = _MemoryAuthStorage()
        ..tokens = const SessionTokens(
          accessToken: 'old-access',
          refreshToken: 'old-refresh',
        );
      final adapter = _NoNetworkAdapter();
      final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
        ..httpClientAdapter = adapter;
      final container = ProviderContainer(
        overrides: [
          networkSettingsProvider.overrideWith(_OfflineSettings.new),
          localDatabaseProvider.overrideWith((ref) async => database),
          sessionStorageProvider.overrideWithValue(storage),
          authRepositoryProvider.overrideWithValue(
            AuthRepository(dio, storage),
          ),
        ],
      );
      addTearDown(container.dispose);

      final user = await container.read(sessionProvider.future);
      expect(
        user,
        isNull,
        reason:
            'Only an explicit saved identity or sign-in may restore a session',
      );
      expect(database.syncMetadata('local_session_user_id'), isNull);
      expect(database.entityRecords('company'), isNotEmpty);
      expect(database.entityRecords('product'), isNotEmpty,
          reason: 'Seeded starter product (SEED-001) is part of the local workspace');
      final credential = await storage.readLocalCredential(
        defaultAdminIdentifier,
      );
      expect(credential, isNotNull);
      expect(credential, isNot(contains(defaultAdminPassword)));
      expect(adapter.calls, 0);
    },
  );

  test('new installations default to offline with the configured API URL', () {
    const settings = NetworkSettings.defaults();
    expect(settings.mode, NetworkMode.offline);
    expect(settings.syncEnabled, isFalse);
    expect(settings.apiBaseUrl, apiBaseUrl);
    expect(settings.cloudApiBaseUrl, apiBaseUrl);
  });

  test('restores and authenticates a saved user entirely offline', () async {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(database.close);
    const user = {
      'id': 'user-1',
      'email': 'owner@example.test',
      'display_name': 'Owner',
      'companyRoles': <Object>[],
    };
    LocalEntityStore(database)
        .put(type: 'session_user', id: 'user-1', payload: user);
    database.setSyncMetadata('local_session_user_id', 'user-1');
    final storage = _MemoryAuthStorage();
    await LocalAuthService(
      storage,
    ).rememberVerifiedPassword('owner@example.test', 'local-strong-password');
    final adapter = _NoNetworkAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
      ..httpClientAdapter = adapter;
    final container = ProviderContainer(
      overrides: [
        networkSettingsProvider.overrideWith(_OfflineSettings.new),
        localDatabaseProvider.overrideWith((ref) async => database),
        sessionStorageProvider.overrideWithValue(storage),
        authRepositoryProvider.overrideWithValue(AuthRepository(dio, storage)),
      ],
    );
    addTearDown(container.dispose);

    expect(
      (await container.read(sessionProvider.future))?.email,
      'owner@example.test',
    );
    await container.read(sessionProvider.notifier).signOut();
    await container
        .read(sessionProvider.notifier)
        .signIn('owner@example.test', 'local-strong-password');
    expect(container.read(sessionProvider).value?.email, 'owner@example.test');
    expect(adapter.calls, 0);
  });

  test('local admin password change remains offline and device-scoped', () async {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(database.close);
    final storage = _MemoryAuthStorage();
    final adapter = _NoNetworkAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
      ..httpClientAdapter = adapter;
    final container = ProviderContainer(
      overrides: [
        networkSettingsProvider.overrideWith(_OfflineSettings.new),
        localDatabaseProvider.overrideWith((ref) async => database),
        sessionStorageProvider.overrideWithValue(storage),
        authRepositoryProvider.overrideWithValue(AuthRepository(dio, storage)),
      ],
    );
    addTearDown(container.dispose);

    // جهاز جديد بلا جلسة سابقة: الشاشة الأولى هي الدخول، فلا جلسة قبل signIn.
    expect(await container.read(sessionProvider.future), isNull);
    await container
        .read(sessionProvider.notifier)
        .signIn(defaultAdminIdentifier, defaultAdminPassword);
    expect(container.read(sessionProvider).value?.isLocalAdmin, isTrue);
    expect(container.read(sessionProvider).value?.mustChangePassword, isTrue);
    await container
        .read(sessionProvider.notifier)
        .changeLocalPassword('new-admin-password-123');
    expect(
      container.read(sessionProvider).error,
      isNull,
      reason:
          'Password-change errors must not be hidden behind prior session data',
    );
    expect(container.read(sessionProvider).value?.mustChangePassword, isFalse);
    expect(adapter.calls, 0);
  });
}

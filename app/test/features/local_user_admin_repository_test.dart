import 'dart:convert';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/local_auth_service.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/core/session/session_storage.dart';
import 'package:app/features/account/local_user_admin_repository.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

class _MemoryStorage implements SessionStorage, LocalCredentialStorage {
  final credentials = <String, String>{};
  SessionTokens? tokens;

  @override
  Future<void> clear() async => tokens = null;

  @override
  Future<String?> readLocalCredential(String identifier) async =>
      credentials[identifier.trim().toLowerCase()];

  @override
  Future<void> writeLocalCredential(String identifier, String encoded) async =>
      credentials[identifier.trim().toLowerCase()] = encoded;

  @override
  Future<SessionTokens?> read() async => tokens;

  @override
  Future<void> write(SessionTokens value, {bool? persist}) async =>
      tokens = value;
}

class _OfflineSettings extends NetworkSettingsController {
  @override
  NetworkSettings build() => const NetworkSettings.defaults();

  @override
  Future<void> waitUntilLoaded() async {}
}

// Fixture only. This test is not executed during source-only verification rounds.
class _FixtureSession extends SessionController {
  @override
  Future<SessionUser?> build() async {
    final database = await ref.read(localDatabaseProvider.future);
    final id = database.syncMetadata('local_session_user_id');
    final row = id == null
        ? null
        : LocalEntityStore(database).get('session_user', id);
    return row == null ? null : SessionUser.fromJson(row);
  }
}

void main() {
  late LocalDatabase database;
  late _MemoryStorage storage;
  late ProviderContainer container;
  late LocalUserAdminRepository repository;

  void putUser({
    required String id,
    required String email,
    bool localAdmin = false,
    bool active = true,
    List<String> permissions = const ['companies:manage'],
    String companyId = 'company-1',
  }) {
    LocalEntityStore(database).put(
      type: 'session_user',
      id: id,
      payload: {
        'id': id,
        'email': email,
        'display_name': id,
        'is_local_admin': localAdmin,
        'is_active': active,
        'local_only': true,
        'companyRoles': [
          {
            'companyId': companyId,
            'roles': permissions.contains('companies:manage')
                ? ['admin']
                : ['member'],
            'permissions': permissions,
          },
        ],
      },
    );
  }

  setUp(() async {
    database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    storage = _MemoryStorage();
    database.setSyncMetadata('local_session_user_id', 'actor');
    putUser(id: 'actor', email: 'actor@example.test', localAdmin: true);
    LocalEntityStore(database).put(
      type: 'company',
      id: 'company-1',
      payload: {'id': 'company-1', 'is_active': true, 'local_only': true},
    );
    container = ProviderContainer(
      overrides: [
        localDatabaseProvider.overrideWith((ref) async => database),
        sessionProvider.overrideWith(_FixtureSession.new),
        localAuthServiceProvider.overrideWithValue(LocalAuthService(storage)),
      ],
    );
    await container.read(localDatabaseProvider.future);
    await container.read(sessionProvider.future);
    container.read(selectedCompanyProvider.notifier).select('company-1');
    repository = container.read(localUserAdminRepositoryProvider);
  });

  tearDown(() {
    container.dispose();
    database.close();
  });

  test(
    'SessionUser serializes isActive and defaults legacy records to active',
    () {
      const inactive = SessionUser(
        id: 'inactive',
        email: 'inactive@example.test',
        isActive: false,
      );
      expect(SessionUser.fromJson(inactive.toJson()).isActive, isFalse);
      expect(
        SessionUser.fromJson(const {
          'id': 'legacy',
          'email': 'legacy@example.test',
        }).isActive,
        isTrue,
      );
    },
  );

  test('creates, updates, activates and disables without an outbox', () async {
    final user = await repository.create(
      companyId: 'company-1',
      email: 'New.User@example.test',
      displayName: 'New User',
      password: 'secret-password',
      permissions: const ['reports:read'],
    );
    expect(user['email'], 'new.user@example.test');
    expect(user.containsKey('password'), isFalse);
    expect(user.containsKey('password_hash'), isFalse);
    expect(database.pendingSyncOperations(), isEmpty);

    final encoded = storage.credentials[user['local_credential_id']]!;
    final record = jsonDecode(encoded) as Map<String, dynamic>;
    expect(record['hash'], isNot('secret-password'));
    expect(encoded.contains('secret-password'), isFalse);
    expect(
      await LocalAuthService(storage)
          .verify(user['local_credential_id'].toString(), 'secret-password'),
      isTrue,
    );

    final updated = await repository.update(
      companyId: 'company-1',
      userId: user['id'].toString(),
      displayName: 'Updated User',
      password: 'new-secret-password',
      permissions: const ['reports:read', 'catalog:write'],
    );
    expect(updated['display_name'], 'Updated User');
    expect(updated['is_active'], isTrue);
    expect((updated['companyRoles'] as List).single['permissions'], [
      'catalog:write',
      'reports:read',
    ]);

    await repository.setActive(
      companyId: 'company-1',
      userId: user['id'].toString(),
      isActive: false,
    );
    expect(
      LocalEntityStore(database)
          .get('session_user', user['id'].toString())?['is_active'],
      isFalse,
    );
    await repository.setActive(
      companyId: 'company-1',
      userId: user['id'].toString(),
      isActive: true,
    );
    expect(
      LocalEntityStore(database)
          .get('session_user', user['id'].toString())?['is_active'],
      isTrue,
    );
  });

  test(
    'requires a manager and never accepts an unapproved permission',
    () async {
      putUser(
        id: 'viewer',
        email: 'viewer@example.test',
        permissions: const ['reports:read'],
      );
      database.setSyncMetadata('local_session_user_id', 'viewer');
      await expectLater(
        repository.listForCompany('company-1'),
        throwsA(isA<StateError>()),
      );
      database.setSyncMetadata('local_session_user_id', 'actor');
      await expectLater(
        repository.create(
          companyId: 'company-1',
          email: 'bad@example.test',
          displayName: 'Bad permission',
          password: 'secret-password',
          permissions: const ['permission:not-approved'],
        ),
        throwsA(isA<StateError>()),
      );
    },
  );

  test(
    'rejects administration through a session whose actor was disabled',
    () async {
      putUser(
        id: 'actor',
        email: 'actor@example.test',
        localAdmin: true,
        active: false,
      );
      final store = LocalEntityStore(database);
      final before = jsonEncode(store.list('session_user'));
      final credentialsBefore = Map<String, String>.of(storage.credentials);
      Future<void> expectInactive(Future<Object?> operation) async {
        await expectLater(
          operation,
          throwsA(
            predicate(
              (error) =>
                  error is LocalWriteBlocked &&
                  error.message == 'repository_context_changed',
            ),
          ),
        );
      }

      await expectInactive(repository.listForCompany('company-1'));
      await expectInactive(
        repository.create(
          companyId: 'company-1',
          email: 'new@example.test',
          displayName: 'New User',
          password: 'secret-password',
        ),
      );
      await expectInactive(
        repository.update(
          companyId: 'company-1',
          userId: 'actor',
          displayName: 'Should not update',
        ),
      );
      await expectInactive(
        repository.setActive(
          companyId: 'company-1',
          userId: 'actor',
          isActive: true,
        ),
      );
      expect(
        LocalEntityStore(database).get('session_user', 'actor')?['is_active'],
        isFalse,
      );
      expect(
        store
            .list('session_user')
            .any((row) => row['email'] == 'new@example.test'),
        isFalse,
      );
      expect(jsonEncode(store.list('session_user')), before);
      expect(storage.credentials, credentialsBefore);
    },
  );

  test('isolates user administration to the requested company scope', () async {
    putUser(
      id: 'other-company-user',
      email: 'other@example.test',
      companyId: 'company-2',
      permissions: const ['reports:read'],
    );
    await expectLater(
      repository.update(
        companyId: 'company-1',
        userId: 'other-company-user',
        permissions: const ['companies:manage'],
      ),
      throwsA(
        predicate(
          (error) => (error as StateError).message == 'local_user_not_found',
        ),
      ),
    );
    expect(
      (LocalEntityStore(database)
                  .get('session_user', 'other-company-user')!['companyRoles']
              as List)
          .single['permissions'],
      ['reports:read'],
    );
  });

  test(
    'prevents self disable and the last company manager downgrade',
    () async {
      await expectLater(
        repository.setActive(
          companyId: 'company-1',
          userId: 'actor',
          isActive: false,
        ),
        throwsA(
          predicate(
            (error) => (error as StateError).message == 'cannot_disable_self',
          ),
        ),
      );
      putUser(
        id: 'actor',
        email: 'actor@example.test',
        localAdmin: true,
        permissions: const ['reports:read'],
      );
      putUser(id: 'manager', email: 'manager@example.test');
      await expectLater(
        repository.update(
          companyId: 'company-1',
          userId: 'manager',
          permissions: const ['reports:read'],
        ),
        throwsA(
          predicate(
            (error) =>
                (error as StateError).message == 'cannot_disable_last_manager',
          ),
        ),
      );
      putUser(id: 'second-admin', email: 'second-admin@example.test');
      database.setSyncMetadata('local_session_user_id', 'second-admin');
      final store = LocalEntityStore(database);
      final before = jsonEncode(store.list('session_user'));
      await expectLater(
        repository.setActive(
          companyId: 'company-1',
          userId: 'actor',
          isActive: false,
        ),
        throwsA(
          predicate(
            (error) =>
                error is LocalWriteBlocked &&
                error.message == 'repository_context_changed',
          ),
        ),
      );
      expect(jsonEncode(store.list('session_user')), before);
      expect(store.get('session_user', 'actor')?['is_active'], isTrue);
    },
  );

  test('local sign in rejects an inactive user', () async {
    putUser(
      id: 'inactive',
      email: 'inactive@example.test',
      active: false,
      permissions: const ['reports:read'],
    );
    await LocalAuthService(storage)
        .rememberVerifiedPassword('inactive@example.test', 'secret-password');
    database.setSyncMetadata('local_session_user_id', '');
    final signInContainer = ProviderContainer(
      overrides: [
        networkSettingsProvider.overrideWith(_OfflineSettings.new),
        localDatabaseProvider.overrideWith((ref) async => database),
        sessionStorageProvider.overrideWithValue(storage),
        localAuthServiceProvider.overrideWithValue(LocalAuthService(storage)),
      ],
    );
    addTearDown(signInContainer.dispose);
    final session = signInContainer.read(sessionProvider.notifier);
    expect(await signInContainer.read(sessionProvider.future), isNull);
    await session.signIn(
      'inactive@example.test',
      'secret-password',
      allowOnline: false,
    );
    final outcome = signInContainer.read(sessionProvider);
    expect(outcome.asData, isNull);
    expect(outcome.error, isA<StateError>());
    expect(storage.tokens, isNull);
    expect(database.syncMetadata('local_session_user_id'), isEmpty);
    expect(
      (signInContainer.read(sessionProvider).error as StateError).message,
      'account_inactive',
    );
  });
}

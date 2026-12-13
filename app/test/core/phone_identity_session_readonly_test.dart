import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/local_auth_service.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/core/session/session_storage.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

class _Storage implements SessionStorage, LocalCredentialStorage {
  final credentials = <String, String>{};
  @override
  Future<void> clear() async {}
  @override
  Future<SessionTokens?> read() async => null;
  @override
  Future<void> write(SessionTokens tokens, {bool? persist}) async {}
  @override
  Future<String?> readLocalCredential(String identifier) async =>
      credentials[identifier];
  @override
  Future<void> writeLocalCredential(String identifier, String encoded) async =>
      credentials[identifier] = encoded;
}

class _OfflineSettings extends NetworkSettingsController {
  @override
  NetworkSettings build() => const NetworkSettings.defaults();
  @override
  Future<void> waitUntilLoaded() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('model preserves unique login phone separately from shared contact', () {
    final shared = SessionUser.fromJson({
      'id': 'duplicate-contact-account',
      'phone': '+962791234567',
      'login_phone': null,
      'login_identifier': 'existing-unique-alias@example.invalid',
    });
    expect(shared.phone, '+962791234567');
    expect(shared.loginPhone, isNull);
    expect(
      SessionUser.fromJson(shared.toJson()).loginIdentifier,
      shared.loginIdentifier,
    );
    final principal = SessionUser.fromJson({
      'id': 'original-account',
      'phone': '+962791234567',
      'login_phone': '+962791234567',
    });
    expect(
      SessionUser.fromJson(principal.toJson()).loginPhone,
      '+962791234567',
    );
    for (final bad in ['', 'abc12345678', '+1\n2345678', '+00123456789']) {
      expect(normalizePhoneLoginIdentifier(bad), isNull);
    }
    expect(normalizePhoneLoginIdentifier('00962791234567'), '+962791234567');
    expect(normalizePhoneLoginIdentifier('0771234567'), '0771234567');
  });

  test('offline phone alias uses only the bound existing credential and never the shared contact', () async {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    final storage = _Storage();
    final local = LocalEntityStore(db);
    final container = ProviderContainer(
      overrides: [
        localDatabaseProvider.overrideWith((ref) async => db),
        sessionStorageProvider.overrideWithValue(storage),
        networkSettingsProvider.overrideWith(_OfflineSettings.new),
      ],
    );
    addTearDown(container.dispose);
    await container.read(sessionProvider.future);
    const alias = 'account-existing-1@login.alaber.invalid';
    const secondAlias = 'account-existing-2@login.alaber.invalid';
    local.put(
      type: 'session_user',
      id: 'existing-1',
      payload: {
        'id': 'existing-1',
        'email': '',
        'phone': '+962791234567',
        'login_phone': '+962791234567',
        'login_identifier': alias,
        'local_credential_id': alias,
        'companyRoles': <Object>[],
      },
    );
    local.put(
      type: 'session_user',
      id: 'existing-2',
      payload: {
        'id': 'existing-2',
        'email': '',
        'phone': '+962791234567',
        'login_phone': null,
        'login_identifier': secondAlias,
        'local_credential_id': secondAlias,
        'companyRoles': <Object>[],
      },
    );
    final auth = LocalAuthService(storage);
    await auth.rememberVerifiedPassword(alias, 'original-public-password');
    await auth.rememberVerifiedPassword(
      secondAlias,
      'different-public-password',
    );
    final controller = container.read(sessionProvider.notifier);
    await controller.signIn(
      '00962791234567',
      'original-public-password',
      allowOnline: false,
    );
    expect(container.read(sessionProvider).value?.id, 'existing-1');
    expect(container.read(sessionProvider).value?.isWorkspaceOwner, isFalse);
    expect(container.read(sessionProvider).value?.companyRoles, isEmpty);
    await controller.signOut();
    await controller.signIn(
      '+962791234567',
      'different-public-password',
      allowOnline: false,
    );
    expect(container.read(sessionProvider).hasError, isTrue);
    expect(db.syncMetadata('local_session_user_id'), '');
    await controller.signIn(
      secondAlias,
      'different-public-password',
      allowOnline: false,
    );
    expect(container.read(sessionProvider).value?.id, 'existing-2');
    await controller.signOut();
    // A corrupt/imported cache with two asserted aliases fails closed instead
    // of choosing first/last or trying passwords against multiple identities.
    local.put(
      type: 'session_user',
      id: 'existing-2',
      payload: {
        ...local.get('session_user', 'existing-2')!,
        'login_phone': '+962791234567',
      },
    );
    await controller.signIn(
      '+962791234567',
      'original-public-password',
      allowOnline: false,
    );
    expect(
      container.read(sessionProvider).error.toString(),
      contains('ambiguous_login_identifier'),
    );
    expect(db.syncMetadata('local_session_user_id'), '');
    for (final type in ['order', 'sales_invoice', 'catalog_journal_entry']) {
      expect(local.list(type), isEmpty);
    }
  });
}

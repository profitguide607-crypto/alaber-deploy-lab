// Identity-only fixtures. No financial records, server or real biometrics.
import 'dart:convert';

import 'package:app/core/session/session_providers.dart';
import 'package:app/core/session/device_identity_crypto.dart';
import 'package:app/core/session/local_auth_service.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'device_identity_test_support.dart';
import 'guest_authority_test_support.dart';
import 'online_registration_readonly_test.dart' show RegistrationStorage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late IdentityFixture crypto;
  late GuestProbeFixture f;
  late RegistrationStorage vault;
  late SessionUser owner;
  late Map<String, dynamic> original;
  setUp(() async {
    crypto = IdentityFixture();
    vault = RegistrationStorage();
    f = GuestProbeFixture(
      sessionStorage: vault,
      extraOverrides: [
        identityDeviceKeysProvider.overrideWithValue(crypto.keys),
        identityTrustStoreProvider.overrideWithValue(crypto.trust),
      ],
    );
    await f.initialize();
    original = {
      'id': 'owner-vector',
      'identifier': 'owner',
      'email': 'owner@example.test',
      'display_name': 'Owner',
      'is_active': true,
      'local_only': true,
      'is_local_admin': true,
      'must_change_password': false,
      'companyRoles': [
        {
          'companyId': guestCompany,
          'roles': ['owner'],
          'permissions': ['companies:manage'],
        },
      ],
    };
    f.store.put(type: 'session_user', id: 'owner-vector', payload: original);
    await LocalAuthService(vault)
        .rememberVerifiedPassword('owner', 'public-owner-vector');
    owner = SessionUser.fromJson(original);
    (f.container.read(sessionProvider.notifier) as GuestProbeSession).replace(
      owner,
    );
  });
  tearDown(() {
    f.close();
    crypto.close();
  });
  Future<void> enable([String password = 'public-owner-vector']) => f.container
      .read(sessionProvider.notifier)
      .enableOwnOwnerBiometric(password);
  Future<void> signOut() =>
      f.container.read(sessionProvider.notifier).signOut();
  Future<void> login() => f.container
      .read(sessionProvider.notifier)
      .signInWithDeviceIdentity(owner.id);

  test('enrollment checks password and signed OS proof without changing owner roles or credential', () async {
    final before = jsonEncode(f.store.get('session_user', owner.id));
    final verifier = Map.of(vault.credentials);
    await enable();
    expect(jsonEncode(f.store.get('session_user', owner.id)), before);
    expect(vault.credentials, verifier);
    expect(f.actor!.id, owner.id);
    expect(crypto.keys.messages.single, contains('"action":"enroll"'));
    expect(f.store.get('existing_owner_biometric_v1', owner.id), isNotNull);
    expect(f.store.list('device_identity_v1'), isEmpty);
    expect(f.adapter.seen, isEmpty);
  });
  for (final mode in [NetworkMode.offline, NetworkMode.hybrid]) {
    test(
      'native owner proof stays local with ${mode.name} mode and configured sync',
      () async {
        (f.container.read(
          networkSettingsProvider.notifier,
        ) as GuestProbeSettings).replace(
          const NetworkSettings.defaults().copyWith(
            mode: mode,
            syncEnabled: mode == NetworkMode.hybrid,
            cloudApiBaseUrl: guestIssuer,
            apiBaseUrl: guestIssuer,
          ),
        );
        vault.tokens = null;
        await enable();
        await signOut();
        await login();
        expect(f.actor!.id, owner.id);
        expect(f.actor!.isWorkspaceOwner, isTrue);
        expect(f.actor!.isLocalOnly, isTrue);
        expect(vault.tokens, isNull);
        expect(f.adapter.seen, isEmpty);
        expect(crypto.keys.messages.length, 2);
      },
    );
  }
  test('wrong current password cannot create a native key or enroll admin biometrics', () async {
    await expectLater(enable('wrong-password'), throwsStateError);
    expect(crypto.keys.created, 0);
    expect(f.store.list('existing_owner_biometric_v1'), isEmpty);
  });
  test('an existing signed-out administrator enters the SAME account by native proof', () async {
    await enable();
    await signOut();
    // The prior remote token may be revoked by sign-out; biometric login
    // itself must never call a server or reuse that bearer token.
    expect(
      f.adapter.seen.every((request) => request.path == '/auth/logout'),
      isTrue,
    );
    f.adapter.seen.clear();
    final found = await f.container
        .read(sessionProvider.notifier)
        .findLocalDeviceIdentities('owner');
    expect(found.single.id, owner.id);
    await login();
    expect(f.actor!.id, owner.id);
    expect(f.actor!.isWorkspaceOwner, isTrue);
    expect(f.actor!.companyRoles.keys, owner.companyRoles.keys);
    expect(vault.tokens, isNull);
    expect(crypto.keys.messages.last, contains('"action":"login"'));
    expect(f.adapter.seen, isEmpty);
  });
  test('cancellation creates no accepted binding and does not fake successful activation', () async {
    crypto.keys.reject = true;
    await expectLater(enable(), throwsStateError);
    expect(f.store.list('existing_owner_biometric_v1'), isEmpty);
    expect(crypto.keys.secrets, isEmpty);
    expect(f.actor!.id, owner.id);
  });
  test('password change invalidates old biometric binding, without disabling the new password', () async {
    await enable();
    await f.container
        .read(sessionProvider.notifier)
        .changePassword(newPassword: 'new-public-owner-vector');
    await signOut();
    await expectLater(login(), throwsStateError);
    expect(f.actor, isNull);
    await f.container
        .read(sessionProvider.notifier)
        .signIn('owner', 'new-public-owner-vector', allowOnline: false);
    expect(f.actor!.id, owner.id);
  });
  test('replacement verifier is not accepted even if the SQLite profile is unchanged', () async {
    await enable();
    await LocalAuthService(vault)
        .rememberVerifiedPassword('owner', 'different-public-vector');
    await signOut();
    final before = crypto.keys.messages.length;
    await expectLater(login(), throwsStateError);
    expect(crypto.keys.messages.length, before);
    expect(f.actor, isNull);
  });
  test('deactivation or profile edit cannot inherit the earlier admin biometric binding', () async {
    await enable();
    await signOut();
    f.store.put(
      type: 'session_user',
      id: owner.id,
      payload: {...original, 'is_active': false},
    );
    await expectLater(login(), throwsStateError);
    f.store.put(
      type: 'session_user',
      id: owner.id,
      payload: {...original, 'companyRoles': []},
    );
    await expectLater(login(), throwsStateError);
    expect(f.actor, isNull);
  });
  test('missing independent trust is not recreated by signing in', () async {
    await enable();
    await signOut();
    crypto.trust.pins.clear();
    await expectLater(login(), throwsStateError);
    expect(crypto.trust.pins, isEmpty);
    expect(f.actor, isNull);
  });
  test(
    'stored profile rollback or binding edit is rejected before native sign',
    () async {
      await enable();
      await signOut();
      final record = f.store.get('existing_owner_biometric_v1', owner.id)!;
      f.store.put(
        type: 'existing_owner_biometric_v1',
        id: owner.id,
        payload: {...record, 'revision': 2},
      );
      final before = crypto.keys.messages.length;
      await expectLater(login(), throwsStateError);
      expect(crypto.keys.messages.length, before);
    },
  );
  test(
    'guest or customer cannot enroll using an existing owner password',
    () async {
      await signOut();
      final controller =
          f.container.read(sessionProvider.notifier) as GuestProbeSession;
      controller.replace(
        const SessionUser(
          id: 'local-customer:public',
          email: '',
          isLocalOnly: true,
          isLocalAdmin: true,
        ),
      );
      await expectLater(enable(), throwsStateError);
      expect(crypto.keys.created, 0);
      controller.replace(null);
      await expectLater(enable(), throwsStateError);
    },
  );
  test('scope switch during system enrollment aborts without changing the owner profile', () async {
    crypto.keys.afterSign = () async => f.container
        .read(selectedCompanyProvider.notifier)
        .select('other-company');
    await expectLater(enable(), throwsA(anything));
    expect(f.store.get('existing_owner_biometric_v1', owner.id), isNull);
    expect(
      identityDigest(f.store.get('session_user', owner.id)!),
      identityDigest(original),
    );
    expect(crypto.keys.secrets, isEmpty);
  });
  test(
    'atomic audit failure cannot publish administrator biometrics',
    () async {
      f.raw.execute(
        "CREATE TRIGGER deny_owner_audit BEFORE INSERT ON entity_records WHEN NEW.entity_type = 'identity_device_audit_v1' BEGIN SELECT RAISE(ABORT,'denied'); END",
      );
      await expectLater(enable(), throwsA(anything));
      expect(f.store.get('existing_owner_biometric_v1', owner.id), isNull);
      expect(crypto.keys.secrets, isEmpty);
    },
  );
  test(
    'failed re-enrollment restores the old pin and keeps the old valid factor',
    () async {
      await enable();
      final old = f.store.get('existing_owner_biometric_v1', owner.id)!;
      final pin = Map.of(crypto.trust.pins);
      f.raw.execute(
        "CREATE TRIGGER deny_owner_audit BEFORE INSERT ON entity_records WHEN NEW.entity_type = 'identity_device_audit_v1' BEGIN SELECT RAISE(ABORT,'denied'); END",
      );
      await expectLater(enable(), throwsA(anything));
      expect(f.store.get('existing_owner_biometric_v1', owner.id), old);
      expect(crypto.trust.pins, pin);
      expect(crypto.keys.secrets.keys.toList(), [old['key_id']]);
      f.raw.execute('DROP TRIGGER deny_owner_audit');
      await signOut();
      await login();
      expect(f.actor!.id, owner.id);
    },
  );
  test('re-enrollment uses a new key, preserves rights and cleans only the superseded key', () async {
    await enable();
    final old = f.store.get('existing_owner_biometric_v1', owner.id)!['key_id'];
    await enable();
    final next = f.store.get(
      'existing_owner_biometric_v1',
      owner.id,
    )!['key_id'];
    expect(next, isNot(old));
    expect(crypto.keys.secrets.containsKey(old), isFalse);
    expect(crypto.keys.secrets.containsKey(next), isTrue);
    expect(
      identityDigest(f.store.get('session_user', owner.id)!),
      identityDigest(original),
    );
  });
}

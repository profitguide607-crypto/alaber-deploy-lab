// Identity-only cryptographic fixtures; no real hardware, business or server.
import 'dart:convert';

import 'package:app/core/session/device_identity_keys.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'device_identity_test_support.dart';
import 'guest_authority_test_support.dart';
import 'online_registration_readonly_test.dart' show RegistrationStorage;

class MissingNativeKey extends TestDeviceKeys {
  @override
  Future<String> sign(String id, String publicKey, String message) {
    if (!secrets.containsKey(id)) throw const IdentityKeyUnavailable();
    return super.sign(id, publicKey, message);
  }
}

class RecoveryVault extends RegistrationStorage {
  bool failJournal = false;
  @override
  Future<void> writeLocalCredential(String key, String value) async {
    if (failJournal && key.startsWith('identity-recovery-candidates-v1:')) {
      throw StateError('test_secure_storage_unavailable');
    }
    await super.writeLocalCredential(key, value);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late GuestProbeFixture f;
  late MissingNativeKey keys;
  late TestIdentityTrust trust;
  late RecoveryVault vault;
  late String account, oldKey;
  Map<String, dynamic> record() => f.store.get('device_identity_v1', account)!;
  setUp(() async {
    keys = MissingNativeKey();
    trust = TestIdentityTrust();
    vault = RecoveryVault();
    f = GuestProbeFixture(
      sessionStorage: vault,
      extraOverrides: [
        identityDeviceKeysProvider.overrideWithValue(keys),
        identityTrustStoreProvider.overrideWithValue(trust),
      ],
    );
    await f.initialize();
    await f.container
        .read(sessionProvider.notifier)
        .registerCustomer(name: 'Recovery vector', contact: '+967777123456');
    account = f.actor!.id;
    oldKey = record()['key_id'] as String;
    await f.container.read(sessionProvider.notifier).signOut();
  });
  tearDown(() => f.close());
  Future<void> login() => f.container
      .read(sessionProvider.notifier)
      .signInWithDeviceIdentity(account);

  test('missing native key repairs with the saved secret and fresh platform proof, without a code UI', () async {
    final previousSecret = vault.credentials['identity-recovery-v1:$account'];
    keys.secrets.remove(oldKey);
    await login();
    expect(f.actor!.id, account);
    expect(record()['revision'], 2);
    expect(record()['key_id'], isNot(oldKey));
    expect(
      vault.credentials['identity-recovery-v1:$account'],
      isNot(previousSecret),
    );
    expect(f.actor!.isWorkspaceOwner, isFalse);
    expect(f.actor!.companyRoles, isEmpty);
    expect(f.adapter.seen, isEmpty);
    expect(keys.messages.last, contains('"action":"recover"'));
  });
  test('ordinary user cancellation never creates a replacement key or consumes recovery', () async {
    keys.reject = true;
    final before = Map.of(vault.credentials);
    await expectLater(login(), throwsStateError);
    expect(keys.created, 1);
    expect(record()['revision'], 1);
    expect(vault.credentials, before);
    expect(f.actor, isNull);
  });
  test(
    'revocation cannot be bypassed by a remaining stored recovery secret',
    () async {
      await login();
      await f.container
          .read(sessionProvider.notifier)
          .revokeOwnDeviceIdentity();
      expect(record()['state'], 'revoked');
      await expectLater(login(), throwsStateError);
      expect(keys.created, 1);
      expect(f.actor, isNull);
    },
  );
  test('legacy account without stored secret is not silently repaired or downgraded', () async {
    keys.secrets.remove(oldKey);
    vault.credentials.clear();
    await expectLater(login(), throwsStateError);
    expect(keys.created, 1);
    expect(record()['revision'], 1);
    expect(f.actor, isNull);
  });
  test('another account secret cannot authorize native key repair', () async {
    keys.secrets.remove(oldKey);
    vault.credentials['identity-recovery-v1:$account'] = 'R1-${'a' * 64}';
    await expectLater(login(), throwsStateError);
    expect(keys.created, 1);
    expect(record()['revision'], 1);
  });
  test('failed secure secret journal leaves the old binding unchanged and no session', () async {
    keys.secrets.remove(oldKey);
    vault.failJournal = true;
    await expectLater(login(), throwsStateError);
    expect(record()['revision'], 1);
    expect(record()['key_id'], oldKey);
    expect(f.store.list('device_identity_pending_v1'), isEmpty);
    expect(f.actor, isNull);
    vault.failJournal = false;
    await login();
    expect(f.actor!.id, account);
    expect(record()['revision'], 2);
  });
  test('lost trust acknowledgment retains both secrets and resumes only the matching committed candidate', () async {
    keys.secrets.remove(oldKey);
    trust.failAfter = true;
    await expectLater(login(), throwsStateError);
    final pending = f.store.get('device_identity_pending_v1', account)!;
    final nextKey = (pending['next'] as Map)['key_id'] as String;
    final journal = jsonDecode(
      vault.credentials['identity-recovery-candidates-v1:$account']!,
    ) as List;
    expect(journal.length, 2);
    // Even losing the new key before acknowledgment must use the matching
    // journal secret, not overwrite or revive the old binding.
    keys.secrets.remove(nextKey);
    trust.failAfter = false;
    await login();
    expect(f.actor!.id, account);
    expect(record()['revision'], 3);
    expect(f.store.list('device_identity_pending_v1'), isEmpty);
  });
  test(
    'account or company switch during repair never publishes the new identity',
    () async {
      keys.secrets.remove(oldKey);
      keys.afterSign = () async => f.container
          .read(selectedCompanyProvider.notifier)
          .select('different-company');
      await expectLater(login(), throwsA(anything));
      expect(f.actor, isNull);
      expect(record()['revision'], 1);
      expect(f.store.list('device_identity_pending_v1'), isEmpty);
    },
  );
  test(
    'lost trust pin cannot be replaced merely because a recovery secret exists',
    () async {
      keys.secrets.remove(oldKey);
      trust.pins.remove(account);
      await expectLater(login(), throwsStateError);
      expect(keys.created, 1);
      expect(record()['revision'], 1);
    },
  );
  test(
    'malformed native signature is never treated as hardware-key loss',
    () async {
      keys.replay = true;
      await expectLater(login(), throwsStateError);
      expect(keys.created, 1);
      expect(record()['revision'], 1);
    },
  );
  test('platform adapter converts only the explicit unavailable code to a repair signal', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(
      () => messenger.setMockMethodCallHandler(
        NativeIdentityDeviceKeys.channel,
        null,
      ),
    );
    for (final code in [
      'device_identity_cancelled',
      'device_identity_authentication_failed',
      'device_identity_failed',
    ]) {
      messenger.setMockMethodCallHandler(
        NativeIdentityDeviceKeys.channel,
        (_) async => throw PlatformException(code: code),
      );
      await expectLater(
        const NativeIdentityDeviceKeys().sign('a' * 64, '', '{}'),
        throwsA(isA<PlatformException>()),
      );
    }
    messenger.setMockMethodCallHandler(
      NativeIdentityDeviceKeys.channel,
      (_) async =>
          throw PlatformException(code: 'device_identity_key_unavailable'),
    );
    await expectLater(
      const NativeIdentityDeviceKeys().sign('a' * 64, '', '{}'),
      throwsA(isA<IdentityKeyUnavailable>()),
    );
  });
}

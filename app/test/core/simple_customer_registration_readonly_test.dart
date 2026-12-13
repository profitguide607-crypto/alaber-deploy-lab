// Isolated identity/crypto vectors only; no business transactions or real server.
import 'dart:typed_data';
import 'dart:async';

import 'package:app/core/authorization/permission_policy.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/account/local_backup_secrets.dart';
import 'package:app/features/account/local_data_backup_service.dart';
import 'package:app/features/account/local_user_admin_repository.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'device_identity_test_support.dart';
import 'guest_authority_test_support.dart';
import 'online_registration_readonly_test.dart' show RegistrationStorage;

class DelayedCredentialStorage extends RegistrationStorage {
  Completer<void>? started, release;
  bool failClear = false;
  Completer<void>? clearStarted, releaseClear;
  @override
  Future<void> clear() async {
    if (failClear) throw StateError('secure_storage_unavailable');
    clearStarted?.complete();
    await releaseClear?.future;
    await super.clear();
  }

  @override
  Future<String?> readLocalCredential(String key) async {
    if (started != null &&
        !started!.isCompleted &&
        key.startsWith('credential-v1:')) {
      started!.complete();
      await release!.future;
    }
    return super.readLocalCredential(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late IdentityFixture model;
  late GuestProbeFixture f;
  late DelayedCredentialStorage vault;
  setUp(() async {
    model = IdentityFixture();
    vault = DelayedCredentialStorage();
    f = GuestProbeFixture(
      sessionStorage: vault,
      extraOverrides: [
        identityDeviceKeysProvider.overrideWithValue(model.keys),
        identityTrustStoreProvider.overrideWithValue(model.trust),
      ],
    );
    await f.initialize();
  });
  tearDown(() {
    f.close();
    model.close();
  });

  Future<void> create({bool biometric = true, String kind = 'customer'}) => f
      .container
      .read(sessionProvider.notifier)
      .registerCustomer(
        name: 'Customer vector',
        contact: '+967777123456',
        biometric: biometric,
        password: biometric ? null : 'public-password-vector',
        accountKind: kind,
      );

  test('one biometric approval saves local secret automatically and starts isolated customer session', () async {
    await create();
    final user = f.actor!;
    expect(user.isDeviceCustomer, isTrue);
    expect(user.isWorkspaceOwner, isFalse);
    expect(user.companyRoles, isEmpty);
    expect(model.keys.messages.length, 1);
    expect(vault.tokens, isNull);
    expect(vault.credentials.keys, contains('identity-recovery-v1:${user.id}'));
    final code = vault.credentials['identity-recovery-v1:${user.id}']!;
    expect(code, matches(RegExp(r'^R1-[a-f0-9]{64}$')));
    expect(
      f.raw.select('SELECT payload_json FROM entity_records').toString(),
      isNot(contains(code)),
    );
    expect(f.adapter.seen, isEmpty);
  });
  for (final biometric in [true, false]) {
    test(
      'session storage failure leaves no committed customer (biometric=$biometric)',
      () async {
        vault.failClear = true;
        await expectLater(create(biometric: biometric), throwsStateError);
        expect(f.actor!.isGuest, isTrue);
        expect(f.store.list('session_user'), isEmpty);
        expect(f.store.list('device_identity_v1'), isEmpty);
        expect(model.keys.secrets, isEmpty);
        vault.failClear = false;
        await create(biometric: biometric);
        expect(f.actor!.isCustomerAccount, isTrue);
        expect(f.store.list('session_user'), hasLength(1));
        expect(f.db.syncMetadata('local_session_user_id'), f.actor!.id);
      },
    );
  }

  for (final biometric in [true, false]) {
    test(
      'session marker failure rolls back customer and audit (biometric=$biometric)',
      () async {
        f.raw.execute(
          "CREATE TRIGGER deny_session_marker BEFORE INSERT ON sync_metadata "
          "WHEN NEW.key = 'local_session_user_id' BEGIN SELECT RAISE(IGNORE); END",
        );
        await expectLater(create(biometric: biometric), throwsStateError);
        expect(f.actor!.isGuest, isTrue);
        expect(f.store.list('session_user'), isEmpty);
        expect(f.store.list('device_identity_v1'), isEmpty);
        expect(f.store.list('identity_device_audit_v1'), isEmpty);
        expect(f.store.list('identity_audit_v1'), isEmpty);
        expect(model.keys.secrets, isEmpty);
        f.raw.execute('DROP TRIGGER deny_session_marker');
        await create(biometric: biometric);
        expect(f.actor!.isCustomerAccount, isTrue);
        expect(f.store.list('session_user'), hasLength(1));
      },
    );
  }

  test('guest context replacement during session preparation does not publish customer', () async {
    vault.clearStarted = Completer<void>();
    vault.releaseClear = Completer<void>();
    final pending = create();
    final failure = expectLater(pending, throwsStateError);
    await vault.clearStarted!.future;
    final controller =
        f.container.read(sessionProvider.notifier) as GuestProbeSession;
    const replacement = SessionUser(id: 'new-guest', email: '', isGuest: true);
    controller.replace(replacement);
    vault.releaseClear!.complete();
    await failure;
    expect(f.actor, same(replacement));
    expect(f.store.list('session_user'), isEmpty);
    expect(f.store.list('device_identity_v1'), isEmpty);
    expect(model.keys.secrets, isEmpty);
  });

  test('cancelled biometric verification creates no account and never substitutes password login', () async {
    model.keys.reject = true;
    await expectLater(create(), throwsA(anything));
    expect(f.actor!.isGuest, isTrue);
    expect(f.store.list('device_identity_v1'), isEmpty);
    expect(f.store.list('session_user'), isEmpty);
    expect(vault.credentials, isEmpty);
    expect(f.adapter.seen, isEmpty);
  });
  test('unsupported hardware leaves password registration as an explicit independent option', () async {
    model.keys.hardware = false;
    await expectLater(create(), throwsA(anything));
    expect(f.store.list('session_user'), isEmpty);
    await create(biometric: false);
    expect(f.actor!.isCustomerAccount, isTrue);
    expect(f.actor!.isDeviceCustomer, isFalse);
    expect(f.actor!.isWorkspaceOwner, isFalse);
  });
  test('password customer signs in with the same phone field without biometric keys or inherited tokens', () async {
    await create(biometric: false);
    final id = f.actor!.id;
    expect(model.keys.created, 0);
    expect(
      vault.credentials.values.join(),
      isNot(contains('public-password-vector')),
    );
    final controller = f.container.read(sessionProvider.notifier);
    await controller.signOut();
    await controller.signIn('+967777123456', 'wrong', allowOnline: false);
    expect(f.actor, isNull);
    await controller.signIn(
      '+967777123456',
      'public-password-vector',
      allowOnline: false,
      remember: false,
    );
    expect(f.actor!.id, id);
    expect(f.db.syncMetadata('local_session_user_id'), '');
    expect(vault.tokens, isNull);
    expect(f.adapter.seen, isEmpty);
  });
  test(
    'delayed password proof cannot overwrite a replacement customer session',
    () async {
      await create(biometric: false);
      final controller = f.container.read(sessionProvider.notifier);
      await controller.signOut();
      vault.started = Completer<void>();
      vault.release = Completer<void>();
      final pending = controller.signIn(
        '+967777123456',
        'public-password-vector',
        allowOnline: false,
      );
      await vault.started!.future;
      const replacement = SessionUser(
        id: 'replacement-customer',
        email: 'public@example.test',
      );
      (controller as GuestProbeSession).replace(replacement);
      vault.release!.complete();
      await pending;
      expect(f.actor!.id, replacement.id);
      expect(f.db.syncMetadata('local_session_user_id'), '');
      expect(f.adapter.seen, isEmpty);
    },
  );
  test('merchant choice is a pending request only and never gives staff or payment powers', () async {
    await create(biometric: false, kind: 'merchant');
    final user = f.actor!;
    final row = f.store.get('session_user', user.id)!;
    expect(row['requested_account_kind'], 'merchant');
    expect(row['account_kind_status'], 'pending_review');
    expect(user.hasPermissionFor(guestCompany, 'payments:write'), isFalse);
    expect(user.hasRoleFor(guestCompany, 'owner'), isFalse);
    expect(PermissionPolicy.route(user, '/admin/local-data'), isFalse);
  });
  test('password customer cannot be promoted to administrator by the existing owner editor', () async {
    await create(biometric: false);
    final id = f.actor!.id;
    final owner = {
      'id': 'owner-vector',
      'email': 'owner@example.test',
      'is_local_admin': true,
      'local_only': true,
      'is_active': true,
    };
    f.store.put(type: 'session_user', id: 'owner-vector', payload: owner);
    (f.container.read(sessionProvider.notifier) as GuestProbeSession).replace(
      SessionUser.fromJson(owner),
    );
    f.container.read(selectedCompanyProvider.notifier).select(guestCompany);
    final repo = f.container.read(localUserAdminRepositoryProvider);
    await expectLater(
      repo.update(
        companyId: guestCompany,
        userId: id,
        permissions: ['payments:write'],
      ),
      throwsStateError,
    );
  });
  test('existing phone cannot create a second password account or overwrite a biometric account', () async {
    await create();
    final id = f.actor!.id;
    await f.container.read(sessionProvider.notifier).signOut();
    await expectLater(create(biometric: false), throwsStateError);
    expect(f.store.list('session_user').length, 1);
    expect(
      f.store.get('session_user', id)!['credential_mode'],
      'device-key-v1',
    );
  });
  test('tampered password customer with staff roles is rejected before password verification', () async {
    await create(biometric: false);
    final id = f.actor!.id;
    final row = f.store.get('session_user', id)!;
    await f.container.read(sessionProvider.notifier).signOut();
    f.store.put(
      type: 'session_user',
      id: id,
      payload: {
        ...row,
        'companyRoles': [
          {
            'companyId': guestCompany,
            'roles': ['owner'],
            'permissions': ['companies:manage'],
          },
        ],
      },
    );
    await f.container
        .read(sessionProvider.notifier)
        .signIn('+967777123456', 'public-password-vector', allowOnline: false);
    expect(f.actor, isNull);
    expect(f.adapter.seen, isEmpty);
  });
  test('registration audit failure rolls password account publication back atomically', () async {
    f.raw.execute(
      "CREATE TRIGGER deny_customer_audit BEFORE INSERT ON entity_records WHEN NEW.entity_type = 'identity_audit_v1' BEGIN SELECT RAISE(ABORT, 'audit denied'); END",
    );
    await expectLater(create(biometric: false), throwsA(anything));
    expect(f.store.list('session_user'), isEmpty);
    expect(f.actor!.isGuest, isTrue);
  });
  test('same-device import secret is automatic and bound to owner device and complete file digest', () async {
    final secrets = LocalBackupSecrets(vault);
    final password = LocalBackupSecrets.generate();
    final bytes = await const LocalDataBackupService().encryptBytes(
      Uint8List.fromList([1, 2, 3]),
      password,
    );
    void current() {}
    await secrets.remember(
      'owner',
      'device',
      bytes,
      password,
      assertCurrent: current,
    );
    final stored = await secrets.recall(
      'owner',
      'device',
      bytes,
      assertCurrent: current,
    );
    expect(stored, password);
    expect(await const LocalDataBackupService().decryptBytes(bytes, stored!), [
      1,
      2,
      3,
    ]);
    expect(
      await secrets.recall('other', 'device', bytes, assertCurrent: current),
      isNull,
    );
    expect(
      await secrets.recall('owner', 'other', bytes, assertCurrent: current),
      isNull,
    );
    expect(
      await secrets.recall('owner', 'device', [
        ...bytes,
        0,
      ], assertCurrent: current),
      isNull,
    );
    expect(String.fromCharCodes(bytes), isNot(contains(password)));
  });
  test('missing same-device secret cannot bypass encryption or fall back to an empty secret', () async {
    final secrets = LocalBackupSecrets(vault);
    void current() {}
    expect(
      await secrets.recall('owner', 'device', [1], assertCurrent: current),
      isNull,
    );
    await expectLater(
      secrets.remember(
        'owner',
        'device',
        [1],
        'vector',
        assertCurrent: () => throw StateError('scope changed'),
      ),
      throwsStateError,
    );
    expect(vault.credentials, isEmpty);
  });
}

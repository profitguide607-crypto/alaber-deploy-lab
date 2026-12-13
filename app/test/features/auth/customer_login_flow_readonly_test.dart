// Identity-only isolated fixtures; no business records, production secrets or network.
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/core/authorization/access_registry.dart';
import 'package:app/features/account/local_user_admin_repository.dart';
import 'package:app/core/session/session_storage.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/authorization/permission_policy.dart';
import 'package:app/features/auth/sign_in_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../core/device_identity_test_support.dart';
import 'customer_login_capture_support.dart';

import 'package:app/core/theme/app_theme.dart';

import '../../core/guest_authority_test_support.dart';

void main() {
  setUpAll(loadCustomerLoginFonts);
  late IdentityFixture model;
  late GuestProbeFixture f;
  setUp(() async {
    model = IdentityFixture();
    f = GuestProbeFixture(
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
  Future<String> enroll(String contact, {bool duplicate = false}) async =>
      (await f.container
              .read(sessionProvider.notifier)
              .enrollDeviceIdentity(
                name: 'Customer identity vector',
                contact: contact,
                allowDuplicateContact: duplicate,
              ))
          .user
          .id;

  test('phone formatting and email case resolve local key without signing in or remote requests', () async {
    final id = await enroll('+967777123456');
    final controller = f.container.read(sessionProvider.notifier);
    final signed = model.keys.messages.length;
    final result = await controller.findLocalDeviceIdentities(
      '00967 777-123456',
    );
    expect(result.single.id, id);
    expect(model.keys.messages.length, signed);
    final emailId = await enroll('Buyer@Example.test');
    expect(
      (await controller.findLocalDeviceIdentities(' buyer@example.TEST '))
          .single
          .id,
      emailId,
    );
    expect(f.actor!.isGuest, isTrue);
    expect(f.adapter.seen, isEmpty);
  });
  test(
    'shared contact returns choices, never first-account authentication',
    () async {
      final a = await enroll('+967777123456');
      final b = await enroll('+967777123456', duplicate: true);
      final matches = await f.container
          .read(sessionProvider.notifier)
          .findLocalDeviceIdentities('+967777123456');
      expect(matches.map((m) => m.id).toSet(), {a, b});
      expect(f.actor!.isGuest, isTrue);
      expect(f.db.syncMetadata('local_session_user_id'), isNot(a));
    },
  );
  test(
    'unknown contact cannot create an identity or trigger biometric prompt',
    () async {
      final signed = model.keys.messages.length;
      final matches = await f.container
          .read(sessionProvider.notifier)
          .findLocalDeviceIdentities('unknown@example.test');
      expect(matches, isEmpty);
      expect(model.keys.messages.length, signed);
      expect(LocalEntityStore(f.db).list('session_user'), isEmpty);
    },
  );
  test('temporary session clears previous bearer and selection but keeps customer profile', () async {
    final id = await enroll('buyer@example.test');
    await f.storage.write(
      const SessionTokens(
        accessToken: 'test-access',
        refreshToken: 'test-refresh',
        authority: guestIssuer,
      ),
    );
    await f.container
        .read(sessionProvider.notifier)
        .signInWithDeviceIdentity(id, remember: false);
    expect(f.actor!.id, id);
    expect(f.db.syncMetadata('local_session_user_id'), '');
    expect(await f.storage.read(), isNull);
    expect(f.container.read(selectedCompanyProvider), isNull);
    expect(f.container.read(selectedWarehouseProvider), isNull);
    expect(LocalEntityStore(f.db).get('session_user', id), isNotNull);
    expect(f.actor!.isWorkspaceOwner, isFalse);
    for (final route in [
      '/admin/users',
      '/admin/companies',
      '/admin/catalog',
      '/admin/reports',
      '/admin/local-data',
    ]) {
      expect(
        PermissionPolicy.route(f.actor, route, companyId: guestCompany),
        isFalse,
      );
    }
    expect(f.adapter.seen, isEmpty);
  });
  test('remember choice occurs after valid proof and stores account reference only', () async {
    final id = await enroll('+967777123456');
    final signed = model.keys.messages.length;
    await f.container
        .read(sessionProvider.notifier)
        .signInWithDeviceIdentity(
          id,
          choosePersistence: () async {
            expect(model.keys.messages.length, signed + 1);
            expect(f.actor!.isGuest, isTrue);
            return true;
          },
        );
    expect(f.actor!.id, id);
    expect(f.db.syncMetadata('local_session_user_id'), id);
    expect(await f.storage.read(), isNull);
  });
  test('dismissed session choice does not sign in or overwrite previous session marker', () async {
    final id = await enroll('+967777123456');
    final marker = f.db.syncMetadata('local_session_user_id');
    await f.container
        .read(sessionProvider.notifier)
        .signInWithDeviceIdentity(id, choosePersistence: () async => null);
    expect(f.actor!.isGuest, isTrue);
    expect(f.db.syncMetadata('local_session_user_id'), marker);
  });
  test(
    'revocation during persistence dialog prevents session commit',
    () async {
      final id = await enroll('+967777123456');
      await expectLater(
        f.container
            .read(sessionProvider.notifier)
            .signInWithDeviceIdentity(
              id,
              choosePersistence: () async {
                final store = LocalEntityStore(f.db);
                store.put(
                  type: 'device_identity_v1',
                  id: id,
                  payload: {
                    ...store.get('device_identity_v1', id)!,
                    'state': 'revoked',
                  },
                );
                return true;
              },
            ),
        throwsStateError,
      );
      expect(f.actor!.isGuest, isTrue);
    },
  );
  test(
    'cancelled biometric never opens persistence chooser or creates a session',
    () async {
      final id = await enroll('+967777123456');
      model.keys.reject = true;
      var choices = 0;
      await expectLater(
        f.container
            .read(sessionProvider.notifier)
            .signInWithDeviceIdentity(
              id,
              choosePersistence: () async {
                choices++;
                return true;
              },
            ),
        throwsStateError,
      );
      expect(choices, 0);
      expect(f.actor!.isGuest, isTrue);
    },
  );
  test('switching accounts requires sign-out and fresh proof; profiles remain independent', () async {
    final a = await enroll('+967777123456');
    final b = await enroll('buyer@example.test');
    final controller = f.container.read(sessionProvider.notifier);
    await controller.signInWithDeviceIdentity(a, remember: false);
    await expectLater(controller.signInWithDeviceIdentity(b), throwsStateError);
    await controller.signOut();
    expect(f.actor, isNull);
    expect(f.db.syncMetadata('local_session_user_id'), '');
    await controller.signInWithDeviceIdentity(b, remember: false);
    expect(f.actor!.id, b);
    expect(f.actor!.companyRoles, isEmpty);
    expect(LocalEntityStore(f.db).list('session_user').length, 2);
    expect(LocalEntityStore(f.db).list('device_identity_v1').length, 2);
    expect(f.adapter.seen, isEmpty);
  });
  test('local stores grant only customer ceiling; remote company membership is never inferred', () async {
    f.store.put(
      type: 'company',
      id: 'local-shop',
      payload: {'id': 'local-shop', 'local_only': true, 'is_active': true},
    );
    final id = await enroll('customer@example.test');
    await f.container
        .read(sessionProvider.notifier)
        .signInWithDeviceIdentity(id);
    expect(f.actor!.companyRoles.keys, ['local-shop']);
    expect(f.actor!.companyRoles['local-shop']!.roles, ['customer']);
    expect(
      f.actor!.companyRoles['local-shop']!.permissions.toSet(),
      deviceCustomerPermissionCeiling,
    );
    expect(f.actor!.hasPermissionFor('local-shop', 'orders:write'), isTrue);
    expect(f.actor!.hasPermissionFor(guestCompany, 'orders:write'), isFalse);
    expect(f.actor!.hasPermissionFor('local-shop', 'orders:read:any'), isFalse);
    expect(f.actor!.hasPermissionFor('local-shop', 'payments:write'), isFalse);
  });
  test(
    'even forged owner flags and staff scopes cannot promote a device customer',
    () async {
      final forged = SessionUser(
        id: 'local-account:test',
        email: '',
        isLocalOnly: true,
        isLocalAdmin: true,
        companyRoles: const {
          guestCompany: CompanyRoleScope(
            roles: ['owner', 'admin'],
            permissions: registeredPermissions,
          ),
        },
      );
      expect(forged.isWorkspaceOwner, isFalse);
      for (final permission in registeredPermissions.where(
        (p) => !deviceCustomerPermissionCeiling.contains(p),
      )) {
        expect(forged.hasPermissionFor(guestCompany, permission), isFalse);
        expect(forged.hasPermissionInAnyCompany(permission), isFalse);
      }
      for (final route in [
        '/admin/users',
        '/admin/companies',
        '/admin/catalog',
        '/admin/reports',
        '/account/permissions',
      ]) {
        expect(
          PermissionPolicy.route(forged, route, companyId: guestCompany),
          isFalse,
        );
      }
    },
  );
  test('owner can reduce device-customer permissions but cannot add staff rights or password fallback', () async {
    f.store.put(
      type: 'company',
      id: guestCompany,
      payload: {'id': guestCompany, 'local_only': true, 'is_active': true},
    );
    final id = await enroll('+967777123456');
    // Legacy b63 identities receive a company scope only through an owner action.
    f.store.put(
      type: 'session_user',
      id: id,
      payload: {
        ...f.store.get('session_user', id)!,
        'companyRoles': <dynamic>[],
      },
    );
    const owner = SessionUser(
      id: 'owner-vector',
      email: 'owner@example.test',
      isLocalAdmin: true,
      isLocalOnly: true,
    );
    f.store.put(type: 'session_user', id: owner.id, payload: owner.toJson());
    f.db.setSyncMetadata('local_session_user_id', owner.id);
    (f.container.read(sessionProvider.notifier) as GuestProbeSession).replace(
      owner,
    );
    final repo = f.container.read(localUserAdminRepositoryProvider);
    final listed = await repo.listForCompany(guestCompany);
    expect(listed.any((r) => r['id'] == id), isTrue);
    await repo.update(
      companyId: guestCompany,
      userId: id,
      permissions: ['catalog:read', 'screen:catalog'],
    );
    final scope =
        (f.store.get('session_user', id)!['companyRoles'] as List).single
            as Map;
    expect(scope['roles'], ['customer']);
    expect(scope['permissions'], ['catalog:read', 'screen:catalog']);
    await expectLater(
      repo.update(
        companyId: guestCompany,
        userId: id,
        permissions: ['users:manage'],
      ),
      throwsStateError,
    );
    await expectLater(
      repo.update(
        companyId: guestCompany,
        userId: id,
        password: 'not-a-fallback',
      ),
      throwsStateError,
    );
    await f.container.read(sessionProvider.notifier).signOut();
    await f.container
        .read(sessionProvider.notifier)
        .signInWithDeviceIdentity(id);
    expect(f.actor!.hasPermissionFor(guestCompany, 'orders:write'), isFalse);
    expect(f.actor!.hasPermissionFor(guestCompany, 'catalog:read'), isTrue);
    await expectLater(
      repo.update(
        companyId: guestCompany,
        userId: id,
        permissions: ['orders:write'],
      ),
      throwsStateError,
    );
  });
  for (final width in [360.0, 1024.0]) {
    testWidgets(
      'one-tap customer fingerprint login with visible password and temporary checkbox width=$width',
      (tester) async {
        (f.container.read(
          networkSettingsProvider.notifier,
        ) as GuestProbeSettings).replace(
          f.container
              .read(networkSettingsProvider)
              .copyWith(mode: NetworkMode.offline),
        );
        final id = await tester.runAsync(() => enroll('+967777123456'));
        tester.view.physicalSize = Size(width, 1200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final captureKey = GlobalKey();
        final router = GoRouter(
          initialLocation: '/sign-in',
          routes: [
            GoRoute(path: '/sign-in', builder: (_, _) => const SignInScreen()),
            GoRoute(
              path: '/catalog',
              builder: (_, _) =>
                  const Scaffold(body: Text('customer catalog reached')),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: f.container,
            child: MaterialApp.router(
              theme: AppTheme.light,
              locale: const Locale('ar'),
              supportedLocales: const [Locale('ar'), Locale('en')],
              builder: (context, child) =>
                  RepaintBoundary(key: captureKey, child: child!),
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              routerConfig: router,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await captureCustomerLogin(
          tester,
          captureKey,
          'customer-contact-$width',
        );
        expect(find.byType(TextFormField), findsNWidgets(2));
        final first = tester.getTopLeft(find.byType(TextFormField).first).dy;
        final fingerprint = tester
            .getTopLeft(find.byKey(const Key('device-key-login')))
            .dy;
        final second = tester.getTopLeft(find.byType(TextFormField).last).dy;
        expect(first < fingerprint && fingerprint < second, isTrue);
        expect(find.text('الدخول بالبصمة'), findsOneWidget);
        expect(
          tester.getSize(find.byKey(const Key('device-key-login'))).height,
          greaterThanOrEqualTo(56),
        );
        await tester.enterText(
          find.byType(TextFormField).first,
          '+967777123456',
        );
        await tester.ensureVisible(find.byType(CheckboxListTile));
        await tester.tap(find.byType(CheckboxListTile));
        await tester.pump();
        await tester.ensureVisible(find.byKey(const Key('device-key-login')));
        await tester.runAsync(() async {
          await tester.tap(find.byKey(const Key('device-key-login')));
          await Future<void>.delayed(const Duration(milliseconds: 100));
        });
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byKey(const Key('device-session-temporary')), findsNothing);
        expect(find.byKey(const Key('device-recovery-open')), findsNothing);
        expect(find.text('customer catalog reached'), findsOneWidget);
        expect(f.actor!.id, id);
        expect(f.db.syncMetadata('local_session_user_id'), '');
        expect(
          f.adapter.seen,
          isEmpty,
          reason: f.adapter.seen
              .map((r) => '${r.method} ${r.path}')
              .join(' | '),
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}

import 'package:app/core/session/session_providers.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/features/auth/unified_registration_screen.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/online_registration_readonly_test.dart'
    show RegistrationStorage;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/device_identity_test_support.dart';
import '../../core/guest_authority_test_support.dart';

void main() {
  late IdentityFixture model;
  late GuestProbeFixture f;
  setUp(() async {
    model = IdentityFixture();
    f = GuestProbeFixture(
      sessionStorage: RegistrationStorage(),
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
  test('real notifier enrolls and signs in with device key without remote request or inherited visitor roles', () async {
    final controller = f.container.read(sessionProvider.notifier);
    final created = await controller.enrollDeviceIdentity(
      name: 'Public local user',
      contact: '+967777123456',
    );
    expect(f.actor!.isGuest, isTrue);
    await controller.signInWithDeviceIdentity(created.user.id);
    expect(f.actor!.id, created.user.id);
    expect(f.actor!.isWorkspaceOwner, isFalse);
    expect(f.actor!.companyRoles, isEmpty);
    expect(f.adapter.seen, isEmpty);
    expect(f.container.read(selectedCompanyProvider), isNull);
    expect(f.db.syncMetadata('local_session_user_id'), created.user.id);
    await controller.revokeOwnDeviceIdentity();
    expect(f.actor, isNull);
    expect(
      LocalEntityStore(f.db).get('session_user', created.user.id),
      isNotNull,
    );
  });
  test('real notifier refuses enrollment while an existing account owns the session', () async {
    f.account();
    await expectLater(
      f.container
          .read(sessionProvider.notifier)
          .enrollDeviceIdentity(name: 'Wrong scope', contact: '+967777123456'),
      throwsStateError,
    );
    expect(model.keys.created, 0);
  });
  test('actual company switch while native signer awaits prevents registration writes', () async {
    model.keys.afterSign = () async {
      f.container
          .read(selectedCompanyProvider.notifier)
          .select('other-company');
    };
    await expectLater(
      f.container
          .read(sessionProvider.notifier)
          .enrollDeviceIdentity(name: 'Public user', contact: '+967777123456'),
      throwsA(anything),
    );
    expect(LocalEntityStore(f.db).list('session_user'), isEmpty);
  });
  test('password login cannot bypass a device-bound account, even with the credential flag tampered', () async {
    final controller = f.container.read(sessionProvider.notifier);
    final created = await controller.enrollDeviceIdentity(
      name: 'Public user',
      contact: '+967777123456',
    );
    final local = LocalEntityStore(f.db);
    local.put(
      type: 'session_user',
      id: created.user.id,
      payload: {
        ...local.get('session_user', created.user.id)!,
        'credential_mode': 'password',
      },
    );
    await controller.signIn(
      created.user.id,
      'public-attempt',
      allowOnline: true,
    );
    expect(f.container.read(sessionProvider).hasError, isTrue);
    expect(f.container.read(sessionProvider).asData?.value, isNull);
    expect(f.adapter.seen, isEmpty);
  });
  test('device account cannot create a password fallback through the existing change-password entry', () async {
    final controller = f.container.read(sessionProvider.notifier);
    final created = await controller.enrollDeviceIdentity(
      name: 'Public user',
      contact: '+967777123456',
    );
    await controller.signInWithDeviceIdentity(created.user.id);
    await controller.changePassword(newPassword: 'public-test-vector-only');
    expect(f.container.read(sessionProvider).hasError, isTrue);
    expect(
      LocalEntityStore(f.db)
          .get('session_user', created.user.id)!['local_credential_id'],
      isNull,
    );
    expect(f.adapter.seen, isEmpty);
  });
  for (final width in [360.0, 1024.0]) {
    testWidgets(
      'registration saves biometric credentials automatically and enters account width=$width',
      (tester) async {
        tester.view.physicalSize = Size(width, 1200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final router = GoRouter(
          initialLocation: '/register',
          routes: [
            GoRoute(
              path: '/register',
              builder: (_, _) => const UnifiedRegistrationScreen(),
            ),
            GoRoute(
              path: '/account',
              builder: (_, _) => const Scaffold(body: Text('account entered')),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: f.container,
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(TextFormField), findsNWidgets(2));
        expect(
          find.byKey(const Key('registration-recovery-code')),
          findsNothing,
        );
        expect(find.byKey(const Key('registered-account-id')), findsNothing);
        expect(find.byType(CheckboxListTile), findsNothing);
        await tester.enterText(
          find.byKey(const Key('registration-name')),
          'Public UI user',
        );
        await tester.enterText(
          find.byKey(const Key('registration-phone')),
          '+967777123456',
        );
        await tester.ensureVisible(
          find.byKey(const Key('registration-submit')),
        );
        await tester.runAsync(() async {
          await tester.tap(find.byKey(const Key('registration-submit')));
          await Future<void>.delayed(const Duration(milliseconds: 100));
        });
        await tester.pumpAndSettle();
        expect(find.text('account entered'), findsOneWidget);
        expect(f.actor!.isDeviceCustomer, isTrue);
        expect(model.keys.messages.length, 1);
        expect(LocalEntityStore(f.db).list('device_identity_v1').length, 1);
        expect(f.adapter.seen, isEmpty);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}

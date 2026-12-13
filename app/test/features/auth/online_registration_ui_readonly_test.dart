import 'package:app/core/session/session_providers.dart';
import 'package:app/core/session/local_auth_service.dart';
import 'package:app/features/auth/unified_registration_screen.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

import '../../core/online_registration_readonly_test.dart'
    show RegistrationStorage;

import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../core/guest_authority_test_support.dart';
import 'customer_login_capture_support.dart';

// Widget-only scheduler adapter. The verifier is produced and verified with
// the actual production KDF outside the fake frame clock. Separate core tests
// exercise registration + Argon2 + login without this adapter.
class PreparedPasswordAuth extends LocalAuthService {
  PreparedPasswordAuth(super.storage, this.prepared);
  final String prepared;
  @override
  Future<String> stagePassword(
    String id,
    String password, {
    required void Function() assertCurrent,
  }) async {
    assertCurrent();
    if (password != 'public-test-password') {
      throw StateError('unexpected_test_password');
    }
    return prepared;
  }
}

void main() {
  setUpAll(loadCustomerLoginFonts);
  for (final width in [360.0, 1024.0]) {
    testWidgets(
      'password-only registration uses the existing fields without server setup width=$width',
      (tester) async {
        final storage = RegistrationStorage();
        final realAuth = LocalAuthService(storage);
        final prepared = await tester.runAsync(
          () => realAuth.stagePassword(
            'isolated-widget-vector',
            'public-test-password',
            assertCurrent: () {},
          ),
        );
        final auth = PreparedPasswordAuth(storage, prepared!);
        final f = GuestProbeFixture(
          sessionStorage: storage,
          extraOverrides: [localAuthServiceProvider.overrideWithValue(auth)],
        );
        await f.initialize();
        addTearDown(f.close);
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
              builder: (_, _) =>
                  const Scaffold(body: Text('registered-customer-session')),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: f.container,
            child: MaterialApp.router(
              theme: AppTheme.light,
              routerConfig: router,
              locale: const Locale('ar'),
              supportedLocales: const [Locale('ar'), Locale('en')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (find
            .byKey(const Key('registration-biometric'))
            .evaluate()
            .isNotEmpty) {
          await tester.tap(find.byKey(const Key('registration-biometric')));
          await tester.pumpAndSettle();
        }
        expect(
          find.byKey(const Key('registration-network-password')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('registration-online-mode')), findsNothing);
        expect(f.adapter.seen, isEmpty);
        await tester.enterText(
          find.byKey(const Key('registration-name')),
          'Customer',
        );
        await tester.enterText(
          find.byKey(const Key('registration-phone')),
          'buyer@example.test',
        );
        await tester.enterText(
          find.byKey(const Key('registration-network-password')),
          'public-test-password',
        );
        await tester.ensureVisible(
          find.byKey(const Key('registration-submit')),
        );
        await tester.tap(find.byKey(const Key('registration-submit')));
        for (var i = 0; i < 1000 && f.actor?.isGuest == true; i++) {
          await tester.pump(const Duration(milliseconds: 20));
        }
        await tester.pumpAndSettle();
        expect(
          find.text('registered-customer-session'),
          findsOneWidget,
          reason: find
              .byType(Text)
              .evaluate()
              .map((e) => (e.widget as Text).data)
              .join(' | '),
        );
        expect(
          f.container.read(sessionProvider).asData?.value?.id,
          startsWith('local-customer:'),
        );
        final record = f.store.get('session_user', f.actor!.id)!;
        final verified = await tester.runAsync(
          () => realAuth.verify(
            record['local_credential_id'] as String,
            'public-test-password',
          ),
        );
        expect(verified, isTrue);
        expect(f.adapter.seen, isEmpty);
        expect(find.byKey(const Key('device-session-temporary')), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}

import 'package:app/core/session/session_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/auth/sign_in_screen.dart';
import 'package:app/features/catalog/catalog_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _SignedInSessionController extends SessionController {
  @override
  Future<SessionUser?> build() async => null;

  @override
  Future<void> signIn(
    String identifier,
    String password, {
    bool remember = true,
    bool allowOnline = false,
  }) async {
    state = const AsyncData(
      SessionUser(id: 'local-user', email: 'buyer@example.test'),
    );
  }
}

class _SignedOutSessionController extends SessionController {
  @override
  Future<SessionUser?> build() async => null;

  @override
  Future<void> enterGuest() async {
    state = const AsyncData(
      SessionUser(
        id: 'guest:test-device',
        email: '',
        displayName: 'عميل زائر',
        isGuest: true,
        isLocalOnly: true,
      ),
    );
  }
}

void main() {
  testWidgets('successful sign-in navigates to the registered catalog route', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: '/sign-in',
      routes: [
        GoRoute(path: '/sign-in', builder: (_, _) => const SignInScreen()),
        GoRoute(
          path: '/catalog',
          builder: (_, _) => const Scaffold(
            body: Center(child: Text('catalog route reached')),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(_SignedInSessionController.new),
          companiesProvider.overrideWith(
            (ref) async => const [
              StoreCompany(
                id: 'company-a',
                nameAr: 'شركة ألف',
                nameEn: 'Company A',
                currency: 'YER',
              ),
            ],
          ),
        ],
        child: MaterialApp.router(
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          routerConfig: router,
        ),
      ),
    );
    await _pumpPortal(tester);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'buyer@example.test');
    await tester.enterText(fields.at(1), 'secure-test-password');
    await tester.ensureVisible(find.byType(FilledButton));
    await tester.tap(find.byType(FilledButton));
    await _pumpPortal(tester);

    expect(find.text('catalog route reached'), findsOneWidget);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/catalog');
  });

  testWidgets(
    'portal offers guest entry and explicit device-bound account registration',
    (tester) async {
      final router = GoRouter(
        initialLocation: '/sign-in',
        routes: [
          GoRoute(path: '/sign-in', builder: (_, _) => const SignInScreen()),
          GoRoute(
            path: '/catalog',
            builder: (_, _) => const Scaffold(body: Text('guest catalog')),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionProvider.overrideWith(_SignedOutSessionController.new),
            companiesProvider.overrideWith((ref) async => const []),
          ],
          child: MaterialApp.router(
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            routerConfig: router,
          ),
        ),
      );
      await _pumpPortal(tester);

      expect(find.byKey(const Key('unified-register-link')), findsOneWidget);
      expect(find.byKey(const Key('device-key-login')), findsOneWidget);
      await tester.ensureVisible(find.text('Enter as customer (guest)'));
      await tester.tap(find.text('Enter as customer (guest)'));
      await _pumpPortal(tester);
      expect(find.text('guest catalog'), findsOneWidget);
    },
  );
  testWidgets(
    'small registration icon opens My Account as a guest without adding login fields',
    (tester) async {
      final router = GoRouter(
        initialLocation: '/sign-in',
        routes: [
          GoRoute(path: '/sign-in', builder: (_, _) => const SignInScreen()),
          GoRoute(
            path: '/account',
            builder: (_, _) =>
                const Scaffold(body: Text('my account registration entry')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionProvider.overrideWith(_SignedOutSessionController.new),
            companiesProvider.overrideWith((ref) async => const []),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
          ),
        ),
      );
      await _pumpPortal(tester);
      expect(find.byType(TextFormField), findsNWidgets(2));
      expect(find.byKey(const Key('device-recovery-open')), findsNothing);
      await tester.tap(find.byKey(const Key('unified-register-link')));
      await _pumpPortal(tester);
      expect(find.text('my account registration entry'), findsOneWidget);
      expect(router.routerDelegate.currentConfiguration.uri.path, '/account');
      expect(tester.takeException(), isNull);
    },
  );
}

Future<void> _pumpPortal(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

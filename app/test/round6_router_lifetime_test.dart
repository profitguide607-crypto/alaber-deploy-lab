import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/app/app.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/catalog/catalog_repository.dart';
import 'package:app/features/auth/auth_repository.dart';

class _Session extends SessionController {
  @override
  Future<SessionUser?> build() async => null;
  void loading() => state = const AsyncLoading();
  void fail() =>
      state = AsyncError(StateError('invalid_credentials'), StackTrace.current);
  void user() => state = const AsyncData(
    SessionUser(
      id: 'owner',
      email: 'owner',
      isLocalAdmin: true,
      isLocalOnly: true,
      mustChangePassword: true,
    ),
  );
}

void main() {
  testWidgets(
    'authentication loading does not recreate router or clear input; password gate remains enforced',
    (tester) async {
      final c = ProviderContainer(
        overrides: [
          sessionProvider.overrideWith(_Session.new),
          companiesProvider.overrideWith(
            (ref) async => const <StoreCompany>[
              StoreCompany(
                id: 'a',
                nameAr: 'شركة',
                nameEn: 'Company',
                currency: 'YER',
              ),
            ],
          ),
        ],
      );
      addTearDown(c.dispose);
      await c.read(sessionProvider.future);
      final router = c.read(appRouterProvider);
      router.go('/sign-in');
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp.router(
            routerConfig: router,
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.enterText(find.byType(TextFormField).first, 'owner');
      final notifier = c.read(sessionProvider.notifier) as _Session;
      notifier.loading();
      await tester.pump(const Duration(milliseconds: 50));
      expect(identical(c.read(appRouterProvider), router), isTrue);
      expect(
        (tester.widget(
          find.byType(TextFormField).first,
        ) as TextFormField).controller!.text,
        'owner',
      );
      notifier.fail();
      await tester.pump(const Duration(milliseconds: 100));
      expect(identical(c.read(appRouterProvider), router), isTrue);
      expect(
        (tester.widget(
          find.byType(TextFormField).first,
        ) as TextFormField).controller!.text,
        'owner',
      );
      notifier.user();
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        router.routeInformationProvider.value.uri.path,
        '/change-password',
      );
      expect(tester.takeException(), isNull);
    },
  );
}

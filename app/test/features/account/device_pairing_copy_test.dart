import 'package:app/core/networking/device_pairing.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/account/device_pairing_panel.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Company extends SelectedCompanyController {
  @override
  String? build() => 'test-company';
}

class _Actor extends SessionController {
  _Actor(this.actor);
  final SessionUser actor;
  @override
  Future<SessionUser?> build() async => actor;
}

void main() {
  for (final ar in [false, true]) {
    for (final role in ['guest', 'local', 'connected']) {
      testWidgets('pairing copy and role boundary: $role ${ar ? 'AR' : 'EN'}', (
        tester,
      ) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              selectedCompanyProvider.overrideWith(_Company.new),
              sessionProvider.overrideWith(
                () => _Actor(
                  SessionUser(
                    id: 'test',
                    email: 'test',
                    isGuest: role == 'guest',
                    isLocalOnly: role == 'local',
                    isLocalAdmin: role == 'local',
                  ),
                ),
              ),
              pairedDeviceProvider.overrideWith((ref) async => null),
            ],
            child: MaterialApp(
              locale: Locale(ar ? 'ar' : 'en'),
              supportedLocales: const [Locale('ar'), Locale('en')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              home: const Scaffold(body: DevicePairingPanel()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byType(TextField),
          role == 'connected' ? findsOneWidget : findsNothing,
        );
        expect(find.byType(OutlinedButton), findsNothing);
        if (role == 'local') {
          expect(
            find.textContaining(
              ar ? 'بياناتك المحلية' : 'Your local data stays',
            ),
            findsOneWidget,
          );
        } else if (role == 'connected') {
          expect(
            find.textContaining(ar ? 'خمس دقائق' : 'five minutes'),
            findsOneWidget,
          );
          expect(
            find.text(ar ? 'اعتماد اقتران هذا الجهاز' : 'Pair this device'),
            findsOneWidget,
          );
        }
        if (!ar) {
          expect(
            find.byWidgetPredicate(
              (w) =>
                  w is Text &&
                  RegExp(r'[\u0600-\u06ff]').hasMatch(w.data ?? ''),
            ),
            findsNothing,
          );
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}

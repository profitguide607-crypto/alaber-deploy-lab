import 'package:app/core/session/session_providers.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/auth/sessions_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _OnlineNetworkSettingsController extends NetworkSettingsController {
  @override
  NetworkSettings build() => const NetworkSettings.defaults().copyWith(
    mode: NetworkMode.hybrid,
    syncEnabled: true,
  );
}

class _CloudSessionController extends SessionController {
  @override
  Future<SessionUser?> build() async => const SessionUser(
    id: 'cloud-user',
    email: 'owner@example.test',
  );
}

class _LocalSessionController extends SessionController {
  @override
  Future<SessionUser?> build() async => const SessionUser(
    id: 'local-user',
    email: 'local@example.test',
    displayName: 'المدير المحلي',
    isLocalAdmin: true,
    isLocalOnly: true,
  );
}

void main() {
  testWidgets('shows current and other sessions without exposing family ids', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          networkSettingsProvider.overrideWith(
            _OnlineNetworkSettingsController.new,
          ),
          sessionProvider.overrideWith(_CloudSessionController.new),
          activeSessionsProvider.overrideWith(
            (ref) async => const [
              AuthSession(
                familyId: 'private-current-family-id',
                startedAt: '2026-10-19T00:00:00.000Z',
                expiresAt: '2026-11-18T00:00:00.000Z',
                isCurrent: true,
              ),
              AuthSession(
                familyId: 'private-other-family-id',
                startedAt: '2026-10-18T00:00:00.000Z',
                expiresAt: '2026-11-17T00:00:00.000Z',
                isCurrent: false,
              ),
            ],
          ),
        ],
        child: const MaterialApp(
          locale: Locale('en'),
          supportedLocales: [Locale('ar'), Locale('en')],
          localizationsDelegates: [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: SessionsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('This session'), findsOneWidget);
    expect(find.text('Other session'), findsOneWidget);
    expect(find.byIcon(Icons.logout), findsOneWidget);
    expect(find.textContaining('private-'), findsNothing);
  });

  testWidgets('shows the current local device session without server sessions', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(_LocalSessionController.new),
          activeSessionsProvider.overrideWith(
            (ref) async => throw StateError('server sessions must not be read'),
          ),
        ],
        child: const MaterialApp(
          locale: Locale('ar'),
          supportedLocales: [Locale('ar'), Locale('en')],
          localizationsDelegates: [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: SessionsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('جلسة هذا الجهاز'), findsOneWidget);
    expect(find.textContaining('المدير المحلي'), findsOneWidget);
    expect(find.textContaining('local@example.test'), findsOneWidget);
    expect(find.textContaining('نشطة على هذا الجهاز'), findsOneWidget);
    expect(find.textContaining('إدارة جلسات الأجهزة الأخرى'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

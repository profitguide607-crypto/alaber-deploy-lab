// These are rendered Flutter widgets, NOT physical Android sensor evidence.
import 'package:app/core/session/session_providers.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/auth/change_password_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/guest_authority_test_support.dart';
import 'customer_login_capture_support.dart';

void main() {
  setUpAll(loadCustomerLoginFonts);
  testWidgets(
    'existing owner sees native activation on the actual change-password screen; cancel stays inactive',
    (tester) async {
      final f = GuestProbeFixture();
      await f.initialize();
      addTearDown(f.close);
      (f.container.read(sessionProvider.notifier) as GuestProbeSession).replace(
        const SessionUser(
          id: 'owner',
          email: '',
          displayName: 'الإدارة',
          isLocalOnly: true,
          isLocalAdmin: true,
        ),
      );
      tester.view.physicalSize = const Size(390, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final boundary = GlobalKey();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: f.container,
          child: RepaintBoundary(
            key: boundary,
            child: MaterialApp(
              theme: AppTheme.light,
              debugShowCheckedModeBanner: false,
              locale: const Locale('ar'),
              supportedLocales: const [Locale('ar'), Locale('en')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              home: const ChangePasswordScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('enable-owner-biometric')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await captureCustomerLogin(
        tester,
        boundary,
        'widget-android-owner-change-password',
      );
      await tester.tap(find.byKey(const Key('enable-owner-biometric')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('owner-biometric-password')), findsOneWidget);
      await captureCustomerLogin(
        tester,
        boundary,
        'widget-android-owner-confirmation',
      );
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      expect(f.store.list('existing_owner_biometric_v1'), isEmpty);
      expect(find.text('تم تفعيل البصمة'), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}

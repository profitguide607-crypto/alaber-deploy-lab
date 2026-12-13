// Widget acceptance only: no real sensor or financial data.
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/auth/owner_biometric_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/guest_authority_test_support.dart';

void main() {
  late GuestProbeFixture f;
  const owner = SessionUser(
    id: 'owner',
    email: '',
    isLocalOnly: true,
    isLocalAdmin: true,
  );
  setUp(() async {
    f = GuestProbeFixture();
    await f.initialize();
    (f.container.read(sessionProvider.notifier) as GuestProbeSession).replace(
      owner,
    );
  });
  tearDown(() {
    f.close();
  });
  Future<void> show(WidgetTester tester) => tester.pumpWidget(
    UncontrolledProviderScope(
      container: f.container,
      child: const MaterialApp(home: Scaffold(body: OwnerBiometricButton())),
    ),
  );
  testWidgets(
    'administrator has one compact activation button and cancellation creates no binding',
    (tester) async {
      await show(tester);
      expect(find.byKey(const Key('enable-owner-biometric')), findsOneWidget);
      await tester.tap(find.byKey(const Key('enable-owner-biometric')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('owner-biometric-password')), findsOneWidget);
      final button = tester.widget<OutlinedButton>(find.byType(OutlinedButton));
      expect(button.onPressed, isNull);
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('owner-biometric-password')), findsNothing);
      expect(
        tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
        isNotNull,
      );
      expect(f.store.list('existing_owner_biometric_v1'), isEmpty);
      expect(find.text('تم تفعيل البصمة'), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
  testWidgets(
    'guest or limited customer cannot see administrator biometric activation',
    (tester) async {
      (f.container.read(sessionProvider.notifier) as GuestProbeSession).replace(
        const SessionUser(
          id: 'local-customer:vector',
          email: '',
          isLocalOnly: true,
        ),
      );
      await show(tester);
      expect(find.byKey(const Key('enable-owner-biometric')), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
  testWidgets(
    'unsupported platform never advertises a fake activation button',
    (tester) async {
      await show(tester);
      expect(find.byKey(const Key('enable-owner-biometric')), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );
  testWidgets(
    'switching accounts while password modal is open aborts activation',
    (tester) async {
      await show(tester);
      await tester.tap(find.byKey(const Key('enable-owner-biometric')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('owner-biometric-password')),
        'public-vector',
      );
      (f.container.read(sessionProvider.notifier) as GuestProbeSession).replace(
        null,
      );
      await tester.pump();
      await tester.tap(find.text('متابعة'));
      await tester.pumpAndSettle();
      expect(f.store.list('existing_owner_biometric_v1'), isEmpty);
      expect(find.text('تم تفعيل البصمة'), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}

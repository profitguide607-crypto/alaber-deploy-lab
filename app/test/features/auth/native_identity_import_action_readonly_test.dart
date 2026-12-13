import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/features/account/native_identity_import_action.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/native_identity_test_support.dart';
import '../../core/workspace_scope_test_support.dart';

void main() {
  late NativeIdentityFixture x;
  setUp(() async {
    x = NativeIdentityFixture();
    await x.initialize();
  });
  tearDown(() => x.close());
  Future<void> show(WidgetTester tester, {String language = 'ar'}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: x.container,
        child: MaterialApp(
          theme: AppTheme.light,
          locale: Locale(language),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: NativeIdentityImportAction(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> wait(WidgetTester tester, bool Function() ready) async {
    for (var i = 0; i < 40 && !ready(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(ready(), true);
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester) async {
    await tester.enterText(
      find.byKey(const Key('native-identity-password')),
      scopePassword,
    );
    await tester.tap(find.byKey(const Key('native-identity-open')));
    await tester.pump();
    await wait(tester, () => find.byType(AlertDialog).evaluate().isNotEmpty);
  }

  testWidgets(
    'real owner verification plus separate consent transfers once without changing original local records',
    (tester) async {
      await show(tester);
      expect(x.process.requests, isEmpty);
      final users = x.scope.f.db.entityRecords('session_user');
      await open(tester);
      expect(x.process.requests, isEmpty);
      expect(
        tester
            .widget<TextField>(
              find.byKey(const Key('native-identity-password')),
            )
            .controller!
            .text,
        isEmpty,
      );
      await tester.tap(find.byKey(const Key('native-identity-confirm')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await wait(
        tester,
        () => find
            .textContaining('تأكد نقل تعريفات الحسابات')
            .evaluate()
            .isNotEmpty,
      );
      expect(x.process.requests, hasLength(1));
      expect(x.scope.f.db.entityRecords('session_user'), users);
      expect(x.scope.f.db.pendingSyncCount(), 0);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'cancelling approval sends no verifier or account to the native process',
    (tester) async {
      await show(tester);
      await open(tester);
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      expect(x.process.requests, isEmpty);
      expect(x.scope.f.db.pendingSyncCount(), 0);
    },
  );
  testWidgets(
    'scope switch clears input and disables open consent without controller disposal errors',
    (tester) async {
      await show(tester);
      await open(tester);
      x.container
          .read(selectedWarehouseProvider.notifier)
          .select('other-warehouse');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('native-identity-confirm')),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      expect(x.process.requests, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
  for (final language in ['ar', 'en']) {
    testWidgets(
      '390px $language transfer action has no overflow or technical error label',
      (tester) async {
        await show(tester, language: language);
        expect(tester.takeException(), isNull);
        expect(find.textContaining('native_identity_'), findsNothing);
        expect(x.process.requests, isEmpty);
      },
    );
  }
}

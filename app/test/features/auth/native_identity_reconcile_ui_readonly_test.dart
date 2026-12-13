import 'package:app/core/theme/app_theme.dart';
import 'package:app/features/account/native_identity_import_action.dart';
import 'package:app/features/account/native_identity_reconcile_details.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/native_identity_reconcile_test_support.dart';
import '../../core/workspace_scope_test_support.dart';

void main() {
  late NativeIdentityReconcileFixture x;
  setUp(() async {
    x = NativeIdentityReconcileFixture();
    await x.initialize();
  });
  tearDown(() => x.close());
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

  Future<void> open(WidgetTester tester, {String language = 'ar'}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: x.native.container,
        child: MaterialApp(
          theme: AppTheme.light,
          locale: Locale(language),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const Scaffold(
            body: SingleChildScrollView(child: NativeIdentityImportAction()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('native-identity-password')),
    );
    await tester.enterText(
      find.byKey(const Key('native-identity-password')),
      scopePassword,
    );
    await tester.ensureVisible(find.byKey(const Key('native-identity-open')));
    await tester.tap(find.byKey(const Key('native-identity-open')));
    await wait(
      tester,
      () => find
          .byKey(const Key('native-identity-reconcile-open'))
          .evaluate()
          .isNotEmpty,
    );
    await tester.tap(find.byKey(const Key('native-identity-reconcile-open')));
    await tester.pumpAndSettle();
  }

  Future<void> select(WidgetTester tester) async {
    final panel = find.byType(NativeIdentityReconcileDetails),
        target = find.byKey(const ValueKey('native-identity-target-0'));
    await tester.ensureVisible(panel);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      target,
      80,
      scrollable: find.descendant(of: panel, matching: find.byType(Scrollable)),
    );
    await tester.drag(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(SingleChildScrollView),
      ),
      const Offset(0, -180),
    );
    await tester.pumpAndSettle();
    expect(target.hitTestable(), findsOneWidget);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> preview(WidgetTester tester) async {
    await select(tester);
    await tester.tap(find.byKey(const Key('native-reconcile-preview')));
    await wait(
      tester,
      () => find
          .byKey(const Key('native-reconcile-confirm'))
          .evaluate()
          .isNotEmpty,
    );
  }

  testWidgets(
    'identity targets default off; fresh owner proof and independent displayed-delta approval required',
    (tester) async {
      await open(tester);
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(const ValueKey('native-identity-target-0')),
            )
            .value,
        false,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('native-reconcile-preview')),
            )
            .onPressed,
        isNull,
      );
      await preview(tester);
      expect(x.requests, hasLength(1));
      expect(find.textContaining('Prior identity name'), findsOneWidget);
      await tester.tap(find.byKey(const Key('native-reconcile-confirm')));
      await wait(tester, () => find.byType(AlertDialog).evaluate().isEmpty);
      expect(x.requests, hasLength(2));
      expect(
        x.requests.last['protocol'],
        'native-identity-reconcile-commit-v1',
      );
    },
  );
  testWidgets('cancel identity review never sends a commit', (tester) async {
    await open(tester);
    await preview(tester);
    await tester.tap(find.text('إلغاء').last);
    await tester.pumpAndSettle();
    expect(x.requests, hasLength(1));
  });
  testWidgets('changing identity selection discards prior approval', (
    tester,
  ) async {
    await open(tester);
    await preview(tester);
    await select(tester);
    expect(find.byKey(const Key('native-reconcile-confirm')), findsNothing);
    expect(x.requests, hasLength(1));
  });
  testWidgets('no-change identity cannot be force approved', (tester) async {
    x.changed = false;
    await open(tester);
    await preview(tester);
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const Key('native-reconcile-confirm')),
          )
          .onPressed,
      isNull,
    );
    expect(x.requests, hasLength(1));
  });
  for (final language in ['ar', 'en']) {
    testWidgets(
      '390px $language global identity warning and review hide verifiers and internal identifiers without overflow',
      (tester) async {
        await open(tester, language: language);
        await preview(tester);
        expect(tester.takeException(), isNull);
        for (final text in [
          localScopeOwner,
          scopeCredential,
          'local-argon2id-v1',
          'credential_changed',
          'password_hash',
        ]) {
          expect(find.textContaining(text), findsNothing);
        }
        expect(
          find.textContaining(
            language == 'ar' ? 'جميع الشركات' : 'all companies',
          ),
          findsOneWidget,
        );
      },
    );
  }
}

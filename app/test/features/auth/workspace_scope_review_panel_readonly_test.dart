import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/features/account/workspace_scope_review_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/guest_authority_test_support.dart';
import '../../core/workspace_scope_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late WorkspaceScopeFixture x;
  setUp(() async {
    x = WorkspaceScopeFixture();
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
        container: x.f.container,
        child: MaterialApp(
          locale: Locale(language),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: AppTheme.light,
          home: const Scaffold(
            body: SingleChildScrollView(child: WorkspaceScopeReviewPanel()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester) async {
    for (final entry in {
      'workspace-local-owner': localScopeEmail,
      'workspace-local-password': scopePassword,
      'workspace-remote-company': guestCompany,
      'workspace-remote-warehouse': guestWarehouse,
    }.entries) {
      final field = find.byKey(Key(entry.key));
      await tester.ensureVisible(field);
      await tester.enterText(field, entry.value);
    }
    await tester.ensureVisible(
      find.byKey(const Key('workspace-scope-preview')),
    );
  }

  Future<void> wait(WidgetTester tester, bool Function() complete) async {
    for (var i = 0; i < 35 && !complete(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(complete(), true);
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester) async {
    await fill(tester);
    await tester.tap(find.byKey(const Key('workspace-scope-preview')));
    await tester.pump();
    await wait(tester, () => find.byType(AlertDialog).evaluate().isNotEmpty);
  }

  testWidgets(
    'actual taps require separate consent and save no account, cart or authority activation',
    (tester) async {
      await show(tester);
      expect(x.f.adapter.seen, isEmpty);
      expect(x.mappings, isEmpty);
      final users = x.f.db.entityRecords('session_user');
      await open(tester);
      expect(x.f.adapter.seen, hasLength(1));
      expect(x.mappings, isEmpty);
      expect(find.textContaining('شركة الخادم'), findsOneWidget);
      final field = tester.widget<TextField>(
        find.byKey(const Key('workspace-local-password')),
      );
      expect(field.controller!.text, isEmpty);
      await tester.tap(find.byKey(const Key('workspace-scope-confirm')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await wait(tester, () => x.mappings.length == 1);
      expect(x.f.adapter.seen, hasLength(2));
      expect(x.f.db.entityRecords('session_user'), users);
      expect(x.f.db.pendingSyncCount(), 0);
      expect(find.textContaining('حُفظت المطابقة فقط'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'cancel after password and server verification preserves everything',
    (tester) async {
      await show(tester);
      await open(tester);
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      expect(x.mappings, isEmpty);
      expect(x.f.adapter.seen, hasLength(1));
      expect(x.f.db.pendingSyncCount(), 0);
    },
  );

  testWidgets(
    'scope switch hides old dialog details, clears draft secrets and disables old confirmation',
    (tester) async {
      await show(tester);
      await open(tester);
      x.f.container
          .read(selectedWarehouseProvider.notifier)
          .select('another-warehouse');
      await tester.pumpAndSettle();
      expect(find.textContaining('شركة الخادم'), findsNothing);
      final confirm = tester.widget<FilledButton>(
        find.byKey(const Key('workspace-scope-confirm')),
      );
      expect(confirm.onPressed, isNull);
      expect(x.mappings, isEmpty);
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(
        find.byKey(const Key('workspace-local-password')),
      );
      expect(field.controller!.text, isEmpty);
      final owner = tester.widget<TextField>(
        find.byKey(const Key('workspace-local-owner')),
      );
      expect(owner.controller!.text, isEmpty);
    },
  );

  testWidgets(
    'same local owner still has no permission to activate an offline connection',
    (tester) async {
      (x.f.container.read(sessionProvider.notifier) as GuestProbeSession)
          .replace(
            x.f.actor!,
          ); // Identical identity is not an online permission upgrade.
      (x.f.container.read(
        networkSettingsProvider.notifier,
      ) as GuestProbeSettings).replace(
        x.f.container
            .read(networkSettingsProvider)
            .copyWith(mode: NetworkMode.offline),
      );
      await show(tester);
      final button = tester.widget<FilledButton>(
        find.byKey(const Key('workspace-scope-preview')),
      );
      expect(button.onPressed, isNull);
      expect(x.f.adapter.seen, isEmpty);
    },
  );

  for (final language in ['ar', 'en']) {
    testWidgets(
      '390px $language panel fits without overflow or internal error text',
      (tester) async {
        await show(tester, language: language);
        expect(tester.takeException(), isNull);
        expect(find.byType(WorkspaceScopeReviewPanel), findsOneWidget);
        expect(find.textContaining('workspace_review_'), findsNothing);
        expect(x.f.adapter.seen, isEmpty);
      },
    );
  }
}

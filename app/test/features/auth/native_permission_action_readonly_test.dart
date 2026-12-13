import 'native_definition_widget_support.dart';

import 'package:app/core/routing/app_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/native_permission_test_support.dart';

void main() {
  late NativePermissionFixture x;
  setUp(() async {
    x = NativePermissionFixture();
    await x.initialize();
  });
  tearDown(() => x.close());
  NativeDefinitionWidgetHarness harness() =>
      NativeDefinitionWidgetHarness(x.definitions, permissions: true);
  Future<void> show(WidgetTester t, {String language = 'ar'}) =>
      harness().show(t, language: language);
  Future<void> wait(WidgetTester t, bool Function() ready) =>
      harness().wait(t, ready);
  Future<void> open(WidgetTester t) => harness().open(t);
  testWidgets(
    'separate permission mode requires explicit owner consent and preserves quarantine',
    (tester) async {
      await show(tester);
      expect(x.definitions.native.process.requests, isEmpty);
      await open(tester);
      expect(x.definitions.native.process.requests, isEmpty);
      expect(find.textContaining('لا جمع صلاحيات'), findsOneWidget);
      final detail = find.byKey(const ValueKey('native-permission-scope-0'));
      await tester.ensureVisible(detail);
      await tester.tap(detail);
      await tester.pumpAndSettle();
      expect(find.textContaining('عرض الكتالوج'), findsOneWidget);
      expect(find.textContaining('catalog:read'), findsNothing);
      await tester.tap(find.byKey(const Key('native-identity-confirm')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await wait(
        tester,
        () => x.definitions.native.process.requests.isNotEmpty,
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('تأكد حفظ صلاحيات الشركات'), findsOneWidget);
      expect(x.definitions.native.scope.f.db.pendingSyncCount(), 0);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('cancel permission consent sends no grants', (tester) async {
    await show(tester);
    await open(tester);
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(x.definitions.staged, isEmpty);
    expect(x.definitions.native.process.requests, isEmpty);
  });
  testWidgets('scope change invalidates permission consent before sending', (
    tester,
  ) async {
    await show(tester);
    await open(tester);
    x.definitions.native.container
        .read(selectedWarehouseProvider.notifier)
        .select('other');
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
    expect(x.definitions.native.process.requests, isEmpty);
    expect(tester.takeException(), isNull);
  });
  for (final language in ['ar', 'en']) {
    testWidgets('390px $language explicit mapping fields do not overflow', (
      tester,
    ) async {
      await show(tester, language: language);
      await open(tester);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text(language == 'ar' ? 'إلغاء' : 'Cancel'));
      await tester.pumpAndSettle();
      expect(x.definitions.native.process.requests, isEmpty);
    });
  }
}

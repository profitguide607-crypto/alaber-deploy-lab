import 'native_definition_widget_support.dart';

import 'package:app/core/routing/app_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/native_definition_test_support.dart';
import '../../core/native_cost_center_test_support.dart';

void main() {
  late NativeDefinitionFixture x;
  setUp(() async {
    x = NativeDefinitionFixture();
    await x.initialize();
    seedNativeCostCenters(x);
  });
  tearDown(() => x.close());
  NativeDefinitionWidgetHarness harness() => NativeDefinitionWidgetHarness(x);
  Future<void> show(WidgetTester t, {String language = 'ar'}) =>
      harness().show(t, language: language);
  Future<void> wait(WidgetTester t, bool Function() ready) =>
      harness().wait(t, ready);
  Future<void> open(WidgetTester t) => harness().open(t);
  testWidgets(
    'owner reviews cost-center count and no access grants in the existing definition action',
    (tester) async {
      await show(tester);
      await tester.tap(find.byKey(const Key('native-definition-cost-centers')));
      await tester.pumpAndSettle();
      expect(find.textContaining('يتبع: فرع محلي'), findsOneWidget);
      expect(find.textContaining(nativeBranchId), findsNothing);
      expect(x.native.process.requests, isEmpty);
      await open(tester);
      expect(x.native.process.requests, isEmpty);
      expect(find.textContaining('لا أرصدة'), findsOneWidget);
      expect(find.textContaining('2 مركز تكلفة'), findsOneWidget);
      expect(find.textContaining('منح وصول لمراكز التكلفة'), findsOneWidget);
      await tester.tap(find.byKey(const Key('native-identity-confirm')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await wait(tester, () => x.committed);
      expect(find.textContaining('تأكد نقل تعريفات المساحة'), findsOneWidget);
      expect(x.native.scope.f.db.pendingSyncCount(), 0);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('cancel cost-center definitions sends no chunk', (tester) async {
    await show(tester);
    await open(tester);
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(x.staged, isEmpty);
    expect(x.native.process.requests, isEmpty);
  });
  testWidgets('scope change cancels cost-center definition consent', (
    tester,
  ) async {
    await show(tester);
    await open(tester);
    x.native.container.read(selectedWarehouseProvider.notifier).select('other');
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
    expect(x.native.process.requests, isEmpty);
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
      expect(x.native.process.requests, isEmpty);
    });
  }
}

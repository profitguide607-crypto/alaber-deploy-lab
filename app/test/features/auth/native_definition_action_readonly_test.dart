import 'native_definition_widget_support.dart';

import 'package:app/core/routing/app_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/native_definition_test_support.dart';

void main() {
  late NativeDefinitionFixture x;
  setUp(() async {
    x = NativeDefinitionFixture();
    await x.initialize();
  });
  tearDown(() => x.close());
  NativeDefinitionWidgetHarness harness() => NativeDefinitionWidgetHarness(x);
  Future<void> show(WidgetTester t, {String language = 'ar'}) =>
      harness().show(t, language: language);
  Future<void> wait(WidgetTester t, bool Function() ready) =>
      harness().wait(t, ready);
  Future<void> open(WidgetTester t) => harness().open(t);
  testWidgets(
    'owner selects missing links and approves canonical definitions in the reused action',
    (tester) async {
      await show(tester);
      expect(x.native.process.requests, isEmpty);
      await open(tester);
      expect(x.native.process.requests, isEmpty);
      expect(find.textContaining('لا أرصدة'), findsOneWidget);
      await tester.tap(find.byKey(const Key('native-identity-confirm')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await wait(tester, () => x.committed);
      expect(find.textContaining('تأكد نقل تعريفات المساحة'), findsOneWidget);
      expect(x.native.scope.f.db.pendingSyncCount(), 0);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('cancel after reviewing links sends no chunk', (tester) async {
    await show(tester);
    await open(tester);
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(x.staged, isEmpty);
    expect(x.native.process.requests, isEmpty);
  });
  testWidgets(
    'scope change hides prior definition approval and prevents all uploads',
    (tester) async {
      await show(tester);
      await open(tester);
      x.native.container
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
      expect(x.native.process.requests, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
  for (final language in ['ar', 'en']) {
    testWidgets('390px $language explicit mapping fields do not overflow', (
      tester,
    ) async {
      await show(tester, language: language);
      expect(tester.takeException(), isNull);
      expect(x.native.process.requests, isEmpty);
    });
  }
}

import 'package:app/features/account/native_permission_review_details.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/native_changed_permission_test_support.dart';
import 'native_definition_widget_support.dart';

void main() {
  late NativeChangedPermissionFixture x;
  setUp(() async {
    x = NativeChangedPermissionFixture();
    await x.initialize();
  });
  tearDown(() => x.close());
  NativeDefinitionWidgetHarness harness() => NativeDefinitionWidgetHarness(
    x.base.original.definitions,
    permissions: true,
  );
  Future<void> open(WidgetTester tester, {String language = 'ar'}) async {
    final source = await tester.runAsync(x.base.parent);
    final staffIndex = source!.permissions!.scopes.indexWhere(
      (scope) => scope.userId == changedPolicyStaff,
    );
    expect(staffIndex, greaterThanOrEqualTo(0));
    await harness().show(tester, language: language);
    await harness().open(tester);
    await tester.tap(find.byKey(const Key('native-permission-reconcile-open')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('native-policy-mode')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<CheckboxListTile>(find.byKey(const Key('native-policy-mode')))
          .value,
      false,
    );
    await tester.tap(find.byKey(const Key('native-policy-mode')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(NativePermissionReviewDetails).last);
    await tester.pumpAndSettle();
    final panel = find.byType(NativePermissionReviewDetails).last;
    expect(
      tester
          .widget<NativePermissionReviewDetails>(panel)
          .transfer
          .scopes
          .map((scope) => scope.userId),
      contains(changedPolicyStaff),
    );
    final target = find.byKey(ValueKey('native-reconcile-target-$staffIndex'));
    await tester.scrollUntilVisible(
      target,
      100,
      scrollable: find.descendant(of: panel, matching: find.byType(Scrollable)),
    );
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.drag(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(SingleChildScrollView),
      ),
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();
    expect(target.hitTestable(), findsOneWidget);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> preview(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('native-reconcile-preview')));
    await harness().wait(
      tester,
      () => find
          .byKey(const Key('native-reconcile-confirm'))
          .evaluate()
          .isNotEmpty,
    );
  }

  testWidgets(
    'policy mode defaults off and requires exact displayed additions and withdrawals plus independent approval',
    (tester) async {
      await open(tester);
      expect(x.base.requests, isEmpty);
      await preview(tester);
      expect(x.base.requests, hasLength(1));
      expect(find.textContaining('إضافة: تعديل الكتالوج'), findsOneWidget);
      expect(find.textContaining('سحب: عرض الكتالوج'), findsOneWidget);
      expect(find.textContaining('native:v2:'), findsNothing);
      await tester.tap(find.byKey(const Key('native-reconcile-confirm')));
      await harness().wait(
        tester,
        () => find.textContaining('حُفظت عملية المصالحة').evaluate().isNotEmpty,
      );
      expect(x.base.requests, hasLength(2));
    },
  );
  testWidgets(
    'switching policy mode discards the preview instead of silently committing a different mode',
    (tester) async {
      await open(tester);
      await preview(tester);
      await tester.ensureVisible(find.byKey(const Key('native-policy-mode')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('native-policy-mode')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('native-reconcile-confirm')), findsNothing);
      expect(x.base.requests, hasLength(1));
    },
  );
  testWidgets('cancel changed-source permission delta never sends a commit', (
    tester,
  ) async {
    await open(tester);
    await preview(tester);
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(x.base.requests, hasLength(1));
  });
  for (final lang in ['ar', 'en']) {
    testWidgets(
      '390px $lang changed policy review remains localized without overflow or raw permission codes',
      (tester) async {
        await open(tester, language: lang);
        await preview(tester);
        expect(tester.takeException(), isNull);
        expect(find.textContaining('catalog:write'), findsNothing);
        await tester.tap(find.text(lang == 'ar' ? 'إلغاء' : 'Cancel'));
        await tester.pumpAndSettle();
      },
    );
  }
}

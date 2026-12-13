import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/core/routing/app_preferences.dart';

import '../../core/native_permission_reconcile_test_support.dart';
import 'native_definition_widget_support.dart';

void main() {
  late NativePermissionReconcileFixture x;
  setUp(() async {
    x = NativePermissionReconcileFixture();
    await x.initialize();
  });
  tearDown(() => x.close());
  Future<void> open(WidgetTester tester, {String language = 'ar'}) async {
    final h = NativeDefinitionWidgetHarness(
      x.original.definitions,
      permissions: true,
    );
    await h.show(tester, language: language);
    await h.open(tester);
    await tester.tap(find.byKey(const Key('native-permission-reconcile-open')));
    await tester.pumpAndSettle();
  }

  Future<void> select(WidgetTester tester) async {
    final target = find.byKey(const ValueKey('native-reconcile-target-0'));
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> preview(WidgetTester tester) async {
    await select(tester);
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const Key('native-reconcile-preview')),
          )
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.byKey(const Key('native-reconcile-preview')));
    await NativeDefinitionWidgetHarness(
      x.original.definitions,
      permissions: true,
    ).wait(
      tester,
      () => find
          .byKey(const Key('native-reconcile-confirm'))
          .evaluate()
          .isNotEmpty,
    );
    expect(find.textContaining('لم تتأكد المصالحة'), findsNothing);
  }

  testWidgets(
    'no default selection, preview is read-only, independent explicit approval sends commit',
    (tester) async {
      await open(tester);
      expect(x.requests, isEmpty);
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
      expect(find.textContaining('ستعاد الرابطة'), findsOneWidget);
      expect(find.textContaining('native:v1:'), findsNothing);
      await tester.tap(find.byKey(const Key('native-reconcile-confirm')));
      await NativeDefinitionWidgetHarness(
        x.original.definitions,
        permissions: true,
      ).wait(
        tester,
        () => find.textContaining('حُفظت عملية المصالحة').evaluate().isNotEmpty,
      );
      expect(x.requests, hasLength(2));
      expect(find.textContaining('حُفظت عملية المصالحة'), findsOneWidget);
    },
  );
  testWidgets('cancel after preview cannot send commit', (tester) async {
    await open(tester);
    await preview(tester);
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(x.requests, hasLength(1));
  });
  testWidgets(
    'changing selection discards old preview instead of reusing old approval',
    (tester) async {
      await open(tester);
      await preview(tester);
      await select(tester);
      expect(find.byKey(const Key('native-reconcile-confirm')), findsNothing);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('native-reconcile-preview')),
            )
            .onPressed,
        isNull,
      );
      expect(x.requests, hasLength(1));
    },
  );
  testWidgets(
    'scope change invalidates prior explicit approval without any commit',
    (tester) async {
      await open(tester);
      await preview(tester);
      x.original.definitions.native.container
          .read(selectedWarehouseProvider.notifier)
          .select('changed');
      await tester.pump(const Duration(milliseconds: 600));
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('native-reconcile-confirm')),
            )
            .onPressed,
        isNull,
      );
      expect(x.requests, hasLength(1));
    },
  );
  testWidgets('already present bindings cannot be force-restored', (
    tester,
  ) async {
    x.missing = false;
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
      '390px $language selected-scope preview has no overflow or internal hashes',
      (tester) async {
        await open(tester, language: language);
        await preview(tester);
        expect(tester.takeException(), isNull);
        expect(find.textContaining('native:v1:'), findsNothing);
        await tester.tap(find.text(language == 'ar' ? 'إلغاء' : 'Cancel'));
        await tester.pumpAndSettle();
      },
    );
  }
}

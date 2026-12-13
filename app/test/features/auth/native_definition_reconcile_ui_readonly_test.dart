import 'package:app/features/account/native_definition_reconcile_details.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/native_definition_reconcile_test_support.dart';
import '../../core/workspace_scope_test_support.dart';
import 'native_definition_widget_support.dart';

void main() {
  late NativeDefinitionReconcileFixture x;
  setUp(() async {
    x = NativeDefinitionReconcileFixture();
    await x.initialize();
  });
  tearDown(() => x.close());
  NativeDefinitionWidgetHarness getHarness() =>
      NativeDefinitionWidgetHarness(x.original);
  Future<void> open(WidgetTester tester, {String language = 'ar'}) async {
    await getHarness().show(tester, language: language);
    await getHarness().open(tester);
    await tester.tap(find.byKey(const Key('native-definition-reconcile-open')));
    await tester.pumpAndSettle();
    expect(find.byType(NativeDefinitionReconcileDetails), findsOneWidget);
  }

  Future<void> preview(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('native-reconcile-preview')));
    await getHarness().wait(
      tester,
      () => find
          .byKey(const Key('native-reconcile-confirm'))
          .evaluate()
          .isNotEmpty,
    );
  }

  Future<void> accept(WidgetTester tester) async {
    final checkbox = find.byKey(
      const Key('native-definition-reconcile-accept'),
    );
    await tester.ensureVisible(checkbox);
    await tester.pumpAndSettle();
    expect(checkbox.hitTestable(), findsOneWidget);
    await tester.tap(checkbox);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'definition commit requires independent explicit acceptance after verified review',
    (tester) async {
      await open(tester);
      expect(
        find.byKey(const Key('native-definition-reconcile-accept')),
        findsNothing,
      );
      await preview(tester);
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(const Key('native-definition-reconcile-accept')),
            )
            .value,
        false,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('native-reconcile-confirm')),
            )
            .onPressed,
        isNull,
      );
      expect(
        x.requests.where(
          (r) => r['protocol'] == 'native-definition-reconcile-commit-v1',
        ),
        isEmpty,
      );
      await accept(tester);
      await tester.tap(find.byKey(const Key('native-reconcile-confirm')));
      await getHarness().wait(
        tester,
        () => find.byType(AlertDialog).evaluate().isEmpty,
      );
      expect(
        x.requests.where(
          (r) => r['protocol'] == 'native-definition-reconcile-commit-v1',
        ),
        hasLength(1),
      );
    },
  );
  testWidgets(
    'cancel staged definition review does not apply canonical changes',
    (tester) async {
      await open(tester);
      await preview(tester);
      await tester.tap(find.text('إلغاء').last);
      await tester.pumpAndSettle();
      expect(
        x.requests.where(
          (r) => r['protocol'] == 'native-definition-reconcile-commit-v1',
        ),
        isEmpty,
      );
    },
  );
  testWidgets('changed source disables previously accepted definition review', (
    tester,
  ) async {
    await open(tester);
    await preview(tester);
    await accept(tester);
    final row = x.original.native.scope.store.get(
      'company',
      localScopeCompany,
    )!;
    x.original.native.scope.store.put(
      type: 'company',
      id: localScopeCompany,
      payload: {...row, 'name_en': 'Changed after consent'},
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const Key('native-reconcile-confirm')),
          )
          .onPressed,
      isNull,
    );
    expect(
      x.requests.where(
        (r) => r['protocol'] == 'native-definition-reconcile-commit-v1',
      ),
      isEmpty,
    );
  });
  testWidgets('no-op definition review cannot be force approved', (
    tester,
  ) async {
    x.changed = false;
    await open(tester);
    await preview(tester);
    await accept(tester);
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const Key('native-reconcile-confirm')),
          )
          .onPressed,
      isNull,
    );
  });
  for (final language in ['ar', 'en']) {
    testWidgets(
      '390px $language paged definition review is localized and has no overflow or storage identifiers',
      (tester) async {
        await open(tester, language: language);
        await preview(tester);
        expect(tester.takeException(), isNull);
        for (final text in [
          scopeCredential,
          localScopeOwner,
          localScopeCompany,
          'grants_permissions',
          'source_manifest_json',
        ]) {
          expect(find.textContaining(text), findsNothing);
        }
      },
    );
  }
}

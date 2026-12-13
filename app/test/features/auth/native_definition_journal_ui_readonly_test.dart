import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/native_account_key_live_support.dart';
import '../../core/native_definition_test_support.dart';
import 'native_definition_widget_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late NativeAccountKeyLiveFixture h;
  setUpAll(() async {
    for (final family in ['NotoSansArabic', 'NotoSans']) {
      final loader = FontLoader(family)
        ..addFont(rootBundle.load('assets/fonts/$family-Regular.ttf'));
      await loader.load();
    }
  });
  setUp(() async {
    h = NativeAccountKeyLiveFixture(fullApp: true);
    await h.initialize();
    final store = h.x.native.scope.store,
        id = NativeDefinitionFixture.inventory;
    store.put(
      type: 'ledger_account',
      id: id,
      payload: {
        ...store.get('ledger_account', id)!,
        'name_en': 'Explicit owner inventory revision',
      },
    );
  });
  tearDown(() => h.close());
  for (final locale in ['ar', 'en']) {
    testWidgets(
      'existing $locale owner UI previews and explicitly accepts real definition reconciliation on full 082 AppModule',
      (tester) async {
        final harness = NativeDefinitionWidgetHarness(h.x);
        await harness.show(tester, language: locale);
        await harness.open(tester);
        await tester.tap(
          find.byKey(const Key('native-definition-reconcile-open')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('native-reconcile-preview')));
        final confirm = find.byKey(const Key('native-reconcile-confirm'));
        await harness.wait(tester, () => confirm.evaluate().isNotEmpty);
        expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
        Map<String, dynamic>? before;
        await tester.runAsync(() async {
          before = await h.inspect();
        });
        expect(before!['definition_receipts'], 0);
        final checkbox = find.byKey(
          const Key('native-definition-reconcile-accept'),
        );
        await tester.ensureVisible(checkbox);
        await tester.tap(checkbox);
        await tester.pumpAndSettle();
        await tester.ensureVisible(confirm);
        await tester.tap(confirm);
        await tester.pump();
        await harness.wait(
          tester,
          () => find.byType(AlertDialog).evaluate().isEmpty,
        );
        Map<String, dynamic>? after;
        await tester.runAsync(() async {
          after = await h.inspect();
        });
        expect(after!['definition_receipts'], 1);
        expect(after!['definition_audits'], 1);
        expect(after!['schema'], 82);
        expect(after!['has_083'], false);
        expect(
          (after!['accounts'] as List).firstWhere(
            (r) => r['id'] == NativeDefinitionFixture.inventory,
          )['name_en'],
          'Explicit owner inventory revision',
        );
        expect((after!['business'] as Map).values.every((n) => n == 0), true);
        expect(h.x.native.scope.f.db.pendingSyncCount(), 0);
        expect(tester.takeException(), isNull);
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/native_account_key_live_support.dart';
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
    h = NativeAccountKeyLiveFixture();
    await h.initialize();
  });
  tearDown(() => h.close());
  for (final locale in ['ar', 'en']) {
    testWidgets(
      'existing owner dialog $locale selects keys explicitly and binds only after one confirmation over real sealed <=082 HTTP',
      (tester) async {
        final harness = NativeDefinitionWidgetHarness(h.x);
        await harness.show(tester, language: locale);
        await harness.open(tester);
        await tester.tap(find.byKey(const Key('native-account-keys-open')));
        await tester.pumpAndSettle();
        final previewButton = find.byKey(
          const Key('native-account-keys-preview'),
        );
        expect(tester.widget<FilledButton>(previewButton).onPressed, isNull);
        for (final key in ['assets', 'inventory_transit']) {
          final field = find.byKey(Key('native-account-key-$key'));
          await tester.ensureVisible(field);
          await tester.tap(field);
          await tester.pumpAndSettle();
          await tester.tap(
            find.textContaining(key == 'assets' ? '1000' : '1310').last,
          );
          await tester.pumpAndSettle();
        }
        await tester.ensureVisible(previewButton);
        await tester.tap(previewButton);
        await tester.pump();
        final confirm = find.byKey(const Key('native-account-keys-confirm'));
        await harness.wait(tester, () => confirm.evaluate().isNotEmpty);
        Map<String, dynamic>? before;
        await tester.runAsync(() async {
          before = await h.inspect();
        });
        expect(before!['receipts'], 0);
        expect(h.committed, isNull);
        expect(tester.takeException(), isNull);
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
        expect(after!['receipts'], 1);
        expect(after!['audits'], 1);
        expect(after!['schema'], 82);
        expect(after!['has_083'], false);
        expect((after!['business'] as Map).values.every((n) => n == 0), true);
        expect(
          h.x.native.process.requests
              .where((r) => r['protocol'] == 'native-account-keys-approval2-v1')
              .length,
          1,
        );
        expect(tester.takeException(), isNull);
        // No automatic retry or hidden second owner approval.
        expect(h.committed!['approved'], true);
        expect(h.x.native.scope.f.db.pendingSyncCount(), 0);
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );
  }
  testWidgets(
    'canceling the displayed key review never sends owner consent or writes a receipt',
    (tester) async {
      final harness = NativeDefinitionWidgetHarness(h.x);
      await harness.show(tester, language: 'en');
      await harness.open(tester);
      await tester.tap(find.byKey(const Key('native-account-keys-open')));
      await tester.pumpAndSettle();
      final field = find.byKey(const Key('native-account-key-assets'));
      await tester.ensureVisible(field);
      await tester.tap(field);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('1000').last);
      await tester.pumpAndSettle();
      final preview = find.byKey(const Key('native-account-keys-preview'));
      await tester.ensureVisible(preview);
      await tester.tap(preview);
      await tester.pump();
      await harness.wait(
        tester,
        () => find
            .byKey(const Key('native-account-keys-confirm'))
            .evaluate()
            .isNotEmpty,
      );
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      Map<String, dynamic>? state;
      await tester.runAsync(() async {
        state = await h.inspect();
      });
      expect(state!['receipts'], 0);
      expect(state!['audits'], 0);
      expect(h.committed, isNull);
      expect(tester.takeException(), isNull);
    },
  );
}

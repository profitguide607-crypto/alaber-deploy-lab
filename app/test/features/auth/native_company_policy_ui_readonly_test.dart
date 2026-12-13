import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/native_account_key_live_support.dart';
import '../../core/native_company_policy_test_support.dart';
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
    h = policyLiveFixture();
    await h.initialize();
  });
  tearDown(() => h.close());
  Future<NativeDefinitionWidgetHarness> open(
    WidgetTester tester,
    String locale,
  ) async {
    final harness = NativeDefinitionWidgetHarness(h.x);
    await harness.show(tester, language: locale);
    await harness.open(tester);
    final button = find.byKey(const Key('native-company-policy-open'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    return harness;
  }

  Future<void> preview(
    WidgetTester tester,
    NativeDefinitionWidgetHarness harness,
  ) async {
    final button = find.byKey(const Key('native-company-policy-preview'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump();
    await harness.wait(
      tester,
      () => find
          .byKey(const Key('native-company-policy-confirm'))
          .evaluate()
          .isNotEmpty,
    );
  }

  for (final locale in ['ar', 'en']) {
    testWidgets(
      '$locale owner policy dialog shows real fiscal/cost deltas and commits only after one explicit consent over sealed AppModule',
      (tester) async {
        final source = policyFingerprint(h),
            harness = await open(tester, locale);
        expect(
          find.byKey(const Key('native-company-policy-confirm')),
          findsNothing,
        );
        await preview(tester, harness);
        expect(tester.takeException(), isNull);
        Map<String, dynamic>? before;
        await tester.runAsync(() async {
          before = await h.inspect();
        });
        expect(before!['policy_receipts'], 0);
        expect(
          h.x.native.process.requests.where(
            (r) => r['protocol'] == 'native-company-policy-commit-v1',
          ),
          isEmpty,
        );
        final confirm = find.byKey(const Key('native-company-policy-confirm'));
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
        expect(after!['policy_receipts'], 1);
        expect(after!['policy_audits'], 1);
        final saved = (after!['policies'] as List).single;
        expect(saved['revision'], 1);
        expect(saved['native_source_revision'], 7);
        expect(
          saved['cost_mappings_approved_by'],
          policyRow(h)['cost_mappings_approved_by'],
        );
        expect(policyFingerprint(h), source);
        expect(
          h.x.native.process.requests
              .where((r) => r['protocol'] == 'native-company-policy-commit-v1')
              .length,
          1,
        );
        expect(after!['schema'], 82);
        expect(after!['has_083'], false);
        expect((after!['business'] as Map).values.every((n) => n == 0), true);
        expect(tester.takeException(), isNull);
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );
  }
  testWidgets(
    'canceling policy after technical preflight never writes a fiscal row or a receipt',
    (tester) async {
      final harness = await open(tester, 'en');
      await preview(tester, harness);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      Map<String, dynamic>? state;
      await tester.runAsync(() async {
        state = await h.inspect();
      });
      expect(state!['policy_receipts'], 0);
      expect(state!['policies'], isEmpty);
      expect(
        h.x.native.process.requests.where(
          (r) => r['protocol'] == 'native-company-policy-commit-v1',
        ),
        isEmpty,
      );
    },
  );
  testWidgets(
    'source edit disables already displayed policy consent and no stale command can be sent',
    (tester) async {
      final harness = await open(tester, 'en');
      await preview(tester, harness);
      editPolicy(h, {'revision': 8});
      await tester.pump(const Duration(milliseconds: 600));
      final confirm = find.byKey(const Key('native-company-policy-confirm'));
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(
        h.x.native.process.requests.where(
          (r) => r['protocol'] == 'native-company-policy-commit-v1',
        ),
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'partial source mappings are visibly incomplete and are not filled in or automatically approved',
    (tester) async {
      editPolicy(h, {'rounding_account_id': null});
      final harness = await open(tester, 'en');
      await preview(tester, harness);
      expect(find.textContaining('Mappings are incomplete'), findsOneWidget);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(
        h.x.native.process.requests.where(
          (r) => r['protocol'] == 'native-company-policy-commit-v1',
        ),
        isEmpty,
      );
      expect(policyRow(h)['rounding_account_id'], isNull);
    },
  );
}

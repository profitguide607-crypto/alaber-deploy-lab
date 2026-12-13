import 'package:app/features/account/native_company_settings_snapshot.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/native_account_key_live_support.dart';
import '../../core/native_company_settings_test_support.dart';
import '../../core/workspace_scope_test_support.dart';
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
    h = companySettingsFixture();
    await h.initialize();
  });
  tearDown(() => h.close());
  Future<NativeDefinitionWidgetHarness> open(
    WidgetTester tester,
    String locale,
    String kind,
  ) async {
    final harness = NativeDefinitionWidgetHarness(h.x);
    await harness.show(tester, language: locale);
    await harness.open(tester);
    final button = find.byKey(Key('native-company-settings-$kind-open'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    return harness;
  }

  Future<void> preview(
    WidgetTester tester,
    NativeDefinitionWidgetHarness harness,
  ) async {
    final button = find.byKey(const Key('native-company-settings-preview'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump();
    await harness.wait(
      tester,
      () => find
          .byKey(const Key('native-company-settings-confirm'))
          .evaluate()
          .isNotEmpty,
    );
  }

  for (final kind in ['profile', 'tax']) {
    for (final locale in ['ar', 'en']) {
      testWidgets(
        '$locale $kind dialog reviews exact metadata at 390px and requires one final owner consent',
        (tester) async {
          final source = nativeCompanySettingsSnapshot(
            h.x.native.scope.store,
            localScopeCompany,
            kind,
          ).context;
          final harness = await open(tester, locale, kind);
          expect(
            find.byKey(const Key('native-company-settings-confirm')),
            findsNothing,
          );
          await preview(tester, harness);
          expect(tester.takeException(), isNull);
          Map<String, dynamic>? before;
          await tester.runAsync(() async {
            before = await h.inspect();
          });
          expect(before!['settings_receipts'], 0);
          expect(
            h.x.native.process.requests.where(
              (r) => r['protocol'] == 'native-company-settings-commit-v1',
            ),
            isEmpty,
          );
          final confirm = find.byKey(
            const Key('native-company-settings-confirm'),
          );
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
          expect(after!['settings_receipts'], 1);
          expect(after!['settings_audits'], 1);
          expect(after!['schema'], 82);
          expect(after!['has_083'], false);
          expect((after!['business'] as Map).values.every((n) => n == 0), true);
          expect(
            nativeCompanySettingsSnapshot(
              h.x.native.scope.store,
              localScopeCompany,
              kind,
            ).context,
            source,
          );
          expect(
            h.x.native.process.requests
                .where(
                  (r) => r['protocol'] == 'native-company-settings-commit-v1',
                )
                .length,
            1,
          );
          expect(tester.takeException(), isNull);
        },
        timeout: const Timeout(Duration(minutes: 2)),
      );
    }
    testWidgets(
      '$kind cancel after preflight never applies metadata or consent',
      (tester) async {
        final harness = await open(tester, 'en', kind);
        await preview(tester, harness);
        await tester.tap(find.text('Cancel').last);
        await tester.pumpAndSettle();
        Map<String, dynamic>? state;
        await tester.runAsync(() async {
          state = await h.inspect();
        });
        expect(state!['settings_receipts'], 0);
        expect(
          h.x.native.process.requests.where(
            (r) => r['protocol'] == 'native-company-settings-commit-v1',
          ),
          isEmpty,
        );
      },
    );
    testWidgets('$kind source change disables visible consent without replay', (
      tester,
    ) async {
      final harness = await open(tester, 'en', kind);
      await preview(tester, harness);
      final type = kind == 'profile' ? 'company' : 'local_sales_tax_settings';
      final store = h.x.native.scope.store,
          row = store.get(type, localScopeCompany)!;
      store.put(
        type: type,
        id: localScopeCompany,
        payload: {
          ...row,
          if (kind == 'profile')
            'city': 'Changed original city'
          else
            'revision': 3,
        },
      );
      await tester.pump(const Duration(milliseconds: 600));
      final confirm = find.byKey(const Key('native-company-settings-confirm'));
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(
        h.x.native.process.requests.where(
          (r) => r['protocol'] == 'native-company-settings-commit-v1',
        ),
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    });
  }
}

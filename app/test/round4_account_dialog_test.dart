import 'package:app/features/search/search_providers.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/features/search/search_field.dart';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/guided_text_field.dart';
import 'package:app/features/catalog/catalog_repository.dart';
import 'package:app/features/accounting/payment_account_dialog.dart';

class _BankFixtureCompany extends SelectedCompanyController {
  @override
  String? build() => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final family in ['NotoSansArabic', 'NotoSans']) {
      await (FontLoader(
        family,
      )..addFont(rootBundle.load('assets/fonts/$family-Regular.ttf'))).load();
    }
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  for (final width in [390.0, 768.0, 1440.0]) {
    for (final dark in [false, true]) {
      testWidgets(
        'existing bank dialog supports two currencies and adapts at $width px ${dark ? 'dark' : 'light'}',
        (tester) async {
          tester.view.physicalSize = Size(width, 1100);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          Map<String, dynamic>? result;
          final boundary = GlobalKey();
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                selectedCompanyProvider.overrideWith(_BankFixtureCompany.new),
                localSearchProvider.overrideWith(
                  (ref) async => throw StateError(
                    'no session in metadata-only test fixture',
                  ),
                ),
                currenciesProvider.overrideWith(
                  (ref) async => const [
                    CurrencyUnit('USD', 2),
                    CurrencyUnit('YER', 0),
                  ],
                ),
                paymentLedgerOptionsProvider('a').overrideWith(
                  (ref) async => [
                    {
                      'id': 'a:1110',
                      'code': '1110',
                      'name_ar': 'حساب اختبار',
                      'currencies': 'USD,YER',
                    },
                  ],
                ),
              ],
              child: RepaintBoundary(
                key: boundary,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: dark ? AppTheme.dark : AppTheme.light,
                  locale: const Locale('ar'),
                  supportedLocales: const [Locale('ar')],
                  localizationsDelegates: const [
                    GlobalMaterialLocalizations.delegate,
                    GlobalWidgetsLocalizations.delegate,
                    GlobalCupertinoLocalizations.delegate,
                  ],
                  builder: (c, child) => MediaQuery(
                    data: MediaQuery.of(c)
                        .copyWith(textScaler: const TextScaler.linear(1.3)),
                    child: child!,
                  ),
                  home: Builder(
                    builder: (context) => Scaffold(
                      body: Center(
                        child: FilledButton(
                          onPressed: () async {
                            result = await showDialog<Map<String, dynamic>>(
                              context: context,
                              builder: (_) => const PaymentAccountDialog(
                                companyId: 'a',
                                wallet: false,
                              ),
                            );
                          },
                          child: const Text('إضافة بنك'),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('إضافة بنك'));
          await tester.pumpAndSettle();
          for (final entry in {
            'اسم البنك': 'بنك اختبار',
            'الرمز': 'B-1',
            'اسم الحساب': 'حساب اختبار',
            'الاسم بالإنجليزية': 'Test account',
            'آخر أربعة أرقام': '1234',
          }.entries) {
            final field = find.byWidgetPredicate(
              (w) =>
                  (w is GuidedTextField && w.label == entry.key) ||
                  (w is SearchField && w.label == entry.key),
            );
            await Scrollable.ensureVisible(
              tester.element(field),
              alignment: .5,
            );
            await tester.pumpAndSettle();
            expect(
              tester
                  .widget<TextField>(
                    find.descendant(
                      of: field,
                      matching: find.byType(TextField),
                    ),
                  )
                  .controller!
                  .text,
              isEmpty,
            );
            await tester.enterText(
              find.descendant(of: field, matching: find.byType(TextFormField)),
              entry.value,
            );
            await tester.pump();
          }
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpAndSettle();
          final ledger = find.byType(DropdownButtonFormField<String>);
          await Scrollable.ensureVisible(tester.element(ledger), alignment: .5);
          await tester.pumpAndSettle();
          await tester.tap(ledger);
          await tester.pumpAndSettle();
          await tester.tap(find.text('1110 · حساب اختبار').last);
          await tester.pumpAndSettle();
          for (final code in ['USD', 'YER']) {
            final chip = find.widgetWithText(FilterChip, code);
            await Scrollable.ensureVisible(tester.element(chip), alignment: .5);
            await tester.pumpAndSettle();
            await tester.tap(chip);
            await tester.pumpAndSettle();
            expect(tester.widget<FilterChip>(chip).selected, isTrue);
          }
          expect(tester.takeException(), isNull);
          final out = Platform.environment['QUALITY_EVIDENCE_DIR'];
          if (out != null) {
            await tester.runAsync(() async {
              final image =
                  await (boundary.currentContext!.findRenderObject()!
                          as RenderRepaintBoundary)
                      .toImage();
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              File('$out/bank-dialog-${dark ? 'dark' : 'light'}-390.png')
                  .writeAsBytesSync(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
          await tester.tap(find.text('حفظ'));
          await tester.pumpAndSettle();
          expect(result, isNotNull);
          expect(result!['supportedCurrencies'], ['USD', 'YER']);
          expect(result!['ledgerAccountId'], 'a:1110');
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}

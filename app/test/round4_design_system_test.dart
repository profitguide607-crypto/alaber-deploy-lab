import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/theme/brand_components.dart';
import 'package:app/core/widgets/currency_selector.dart';
import 'package:app/core/widgets/guided_text_field.dart';
import 'package:app/core/formatting/financial_numbers.dart';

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
  double contrast(Color a, Color b) {
    final x = a.computeLuminance(), y = b.computeLuminance();
    return ((x > y ? x : y) + .05) / ((x > y ? y : x) + .05);
  }

  test('brand palette and all semantic actions retain measurable contrast', () {
    expect(contrast(Colors.white, AberPalette.navy), greaterThanOrEqualTo(7));
    expect(
      contrast(AberPalette.gold, AberPalette.navy),
      greaterThanOrEqualTo(4.5),
    );
    for (final color in [
      AberPalette.error,
      AberPalette.success,
      const Color(0xFF8A4B06),
    ]) {
      expect(contrast(Colors.white, color), greaterThanOrEqualTo(4.5));
    }
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      expect(
        theme.filledButtonTheme.style!.minimumSize!.resolve({})!.height,
        52,
      );
      expect(
        theme.outlinedButtonTheme.style!.minimumSize!.resolve({})!.height,
        52,
      );
      expect(theme.navigationBarTheme.backgroundColor, AberPalette.navy);
      expect(theme.appBarTheme.backgroundColor, AberPalette.navy);
      expect(
        theme.filledButtonTheme.style!.textStyle!.resolve({})!.fontFamily,
        'NotoSansArabic',
      );
    }
  });
  test(
    'financial numbers preserve integer minor units without silent rounding',
    () {
      for (final digits in [0, 2, 3, 4]) {
        for (final n in [0, 1, 1250, 10000, 123456789]) {
          expect(
            FinancialNumbers.parseMinor(
              FinancialNumbers.formatMinor(n, digits),
              digits,
            ),
            n,
          );
        }
      }
      expect(FinancialNumbers.parseMinor('١٢٫٥٠', 2), 1250);
      expect(FinancialNumbers.formatMinor(1250, 3), '1.25');
      expect(FinancialNumbers.formatMinor(10000, 2), '100');
      for (final bad in ['', '1.234', '-2', 'NaN', '1e3', '1,2']) {
        expect(
          () => FinancialNumbers.parseMinor(bad, 2),
          throwsFormatException,
        );
      }
      expect(
        () => FinancialNumbers.parseMinor('9007199254740992', 0),
        throwsFormatException,
      );
    },
  );
  test(
    'quantity formatter rejects fractions and text, normalizes Arabic digits',
    () {
      final f = FinancialInputFormatter();
      const old = TextEditingValue(text: '12');
      expect(
        f.formatEditUpdate(old, const TextEditingValue(text: '12a')).text,
        '12',
      );
      expect(
        f.formatEditUpdate(old, const TextEditingValue(text: '12.5')).text,
        '12',
      );
      expect(
        f.formatEditUpdate(old, const TextEditingValue(text: '٠١٢')).text,
        '012',
      );
    },
  );
  for (final dark in [false, true]) {
    for (final width in [390.0, 768.0, 1440.0]) {
      testWidgets(
        'shared controls real taps and layout $width ${dark ? 'dark' : 'light'}',
        (tester) async {
          tester.view.physicalSize = Size(width, 1100);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final text = TextEditingController();
          addTearDown(text.dispose);
          final boundary = GlobalKey();
          var presses = 0;
          String? currency;
          await tester.pumpWidget(
            RepaintBoundary(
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
                      .copyWith(textScaler: TextScaler.linear(1.3)),
                  child: child!,
                ),
                home: Scaffold(
                  appBar: AppBar(title: const Text('المبيعات والموافقات')),
                  bottomNavigationBar: NavigationBar(
                    selectedIndex: 0,
                    destinations: const [
                      NavigationDestination(
                        icon: Icon(Icons.store),
                        label: 'المتجر',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.receipt_long),
                        label: 'الطلبات',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.settings),
                        label: 'الإدارة',
                      ),
                    ],
                  ),
                  body: ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      const BrandSectionTitle(
                        'مراجعة الطلب وإجراءات الاعتماد',
                        icon: Icons.verified_outlined,
                      ),
                      const SizedBox(height: 16),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                'إجمالي الطلب',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const Text(
                                '3,500 ر.ي',
                                style: TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const Text('عينة اختبار للتصميم والتفاعل فقط'),
                              const SizedBox(height: 16),
                              Wrap(
                                spacing: 12,
                                runSpacing: 12,
                                children: [
                                  BrandActionButton(
                                    label: 'موافقة',
                                    action: BrandAction.approve,
                                    onPressed: () => presses++,
                                  ),
                                  BrandActionButton(
                                    label: 'رفض',
                                    action: BrandAction.reject,
                                    onPressed: () => presses++,
                                  ),
                                  BrandActionButton(
                                    label: 'بانتظار المراجعة',
                                    action: BrandAction.pending,
                                    onPressed: () => presses++,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      CurrencyCodeField(
                        codes: const ['USD', 'YER', 'USD'],
                        value: null,
                        onChanged: (v) => currency = v,
                      ),
                      const SizedBox(height: 16),
                      GuidedTextField(
                        controller: text,
                        label: 'مرجع العملية',
                        hint: 'أدخل مرجع العملية هنا',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          for (final label in ['موافقة', 'رفض', 'بانتظار المراجعة']) {
            final button = find.widgetWithText(BrandActionButton, label);
            await Scrollable.ensureVisible(
              tester.element(button),
              alignment: .5,
            );
            await tester.pumpAndSettle();
            expect(tester.getSize(button).height, greaterThanOrEqualTo(52));
            await tester.tap(button);
            await tester.pumpAndSettle();
          }
          expect(presses, 3);
          final field = find.byType(GuidedTextField);
          await Scrollable.ensureVisible(tester.element(field), alignment: .5);
          await tester.pumpAndSettle();
          await tester.tap(field);
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<TextField>(find.byType(TextField))
                .decoration!
                .hintText,
            isNull,
          );
          expect(text.text, isEmpty);
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpAndSettle();
          final dropdown = find.byType(CurrencyCodeField);
          await Scrollable.ensureVisible(
            tester.element(dropdown),
            alignment: .5,
          );
          await tester.pumpAndSettle();
          await tester.tap(dropdown);
          await tester.pumpAndSettle();
          await tester.tap(find.text('USD').last);
          await tester.pumpAndSettle();
          expect(currency, 'USD');
          expect(tester.takeException(), isNull);
          final output = Platform.environment['QUALITY_EVIDENCE_DIR'];
          if (output != null) {
            await tester.runAsync(() async {
              final image =
                  await (boundary.currentContext!.findRenderObject()!
                          as RenderRepaintBoundary)
                      .toImage();
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              File(
                '$output/shared-${dark ? 'dark' : 'light'}-${width.toInt()}.png',
              ).writeAsBytesSync(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
        },
      );
    }
  }
}

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/features/catalog/catalog_hub_screen.dart';
import 'package:app/features/catalog/engine/catalog_engine_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final font in ['NotoSansArabic', 'NotoSans']) {
      await (FontLoader(
        font,
      )..addFont(rootBundle.load('assets/fonts/$font-Regular.ttf'))).load();
    }
  });
  for (final width in [390.0, 768.0, 1440.0]) {
    for (final dark in [false, true]) {
      testWidgets(
        'catalog responsive form keeps fields, values and fixed save action $width dark=$dark',
        (tester) async {
          tester.view.physicalSize = Size(width, 1000);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetViewInsets);
          final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
          final store = LocalEntityStore(db);
          store.put(
            type: 'company',
            id: 'a',
            payload: {
              'id': 'a',
              'name_ar': 'شركة الاختبار',
              'local_only': true,
            },
          );
          store.put(
            type: 'warehouse',
            id: 'w',
            payload: {
              'id': 'w',
              'company_id': 'a',
              'name_ar': 'المستودع الرئيسي',
            },
          );
          final container = ProviderContainer(
            overrides: [
              catalogEngineProvider.overrideWith(
                (ref) async => CatalogEngineRepository(store),
              ),
            ],
          );
          container.read(selectedCompanyProvider.notifier).select('a');
          addTearDown(() {
            container.dispose();
            db.close();
          });
          final boundary = GlobalKey();
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: RepaintBoundary(
                key: boundary,
                child: MaterialApp(
                  theme: dark ? AppTheme.dark : AppTheme.light,
                  locale: const Locale('ar'),
                  supportedLocales: const [Locale('ar')],
                  localizationsDelegates: GlobalMaterialLocalizations.delegates,
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      textScaler: TextScaler.linear(width == 390 ? 1.3 : 1),
                    ),
                    child: child!,
                  ),
                  home: const CatalogHubScreen(),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('إضافة منتج'));
          await tester.pumpAndSettle();
          Finder field(String label) => find.byWidgetPredicate(
            (w) => w is TextField && w.decoration?.labelText == label,
          );
          expect(field('اسم المنتج'), findsOneWidget);
          expect(field('سعر البيع'), findsOneWidget);
          expect(
            tester
                .widget<TextField>(field('الكمية في المستودع'))
                .controller!
                .text,
            isEmpty,
          );
          expect(
            tester.widget<TextField>(field('خصم %')).controller!.text,
            isEmpty,
          );
          if (width == 1440) {
            expect(
              (tester.getTopLeft(field('اسم المنتج')).dy -
                      tester.getTopLeft(field('رمز الصنف SKU')).dy)
                  .abs(),
              lessThan(2),
            );
          }
          await tester.enterText(
            field('اسم المنتج'),
            'منتج محفوظ أثناء التمرير',
          );
          await tester.ensureVisible(field('رابط فيديو المنتج'));
          await tester.pumpAndSettle();
          if (width == 390) {
            tester.view.viewInsets = const FakeViewPadding(bottom: 280);
            await tester.pumpAndSettle();
          }
          final save = find.widgetWithText(FilledButton, 'حفظ');
          expect(save.hitTestable(), findsOneWidget);
          expect(
            tester.getBottomRight(save).dy,
            lessThanOrEqualTo(1000 - (width == 390 ? 280 : 0)),
          );
          expect(
            tester.widget<TextField>(field('اسم المنتج')).controller!.text,
            'منتج محفوظ أثناء التمرير',
          );
          expect(tester.takeException(), isNull);
          final out = Platform.environment['QUALITY_EVIDENCE_DIR'];
          if (out != null) {
            await tester.runAsync(() async {
              final image =
                  await (boundary.currentContext!.findRenderObject()
                          as RenderRepaintBoundary)
                      .toImage();
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              File(
                '$out/catalog-responsive-${width.toInt()}-${dark ? 'dark' : 'light'}.png',
              ).writeAsBytesSync(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
          tester.view.resetViewInsets();
          await tester.pumpAndSettle();
          await tester.tap(find.widgetWithText(TextButton, 'إغلاق'));
          await tester.pumpAndSettle();
        },
      );
    }
  }
}

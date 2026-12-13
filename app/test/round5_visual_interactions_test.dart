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
import 'package:app/core/session/session_providers.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/features/accounting/collection_agents.dart';
import 'package:app/features/accounting/default_chart_of_accounts.dart';
import 'package:app/features/accounting/receipt_voucher_screen.dart';
import 'package:app/features/accounting/journal_entries_screen.dart';
import 'package:app/features/shipping/delivery_categories.dart';
import 'package:app/features/shipping/delivery_categories_screen.dart';

import 'round5_routing_safety_test.dart' show OwnerSession;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    for (final family in ['NotoSansArabic', 'NotoSans']) {
      await (FontLoader(
        family,
      )..addFont(rootBundle.load('assets/fonts/$family-Regular.ttf'))).load();
    }
  });
  for (final width in [390.0, 768.0, 1440.0]) {
    for (final dark in [false, true]) {
      testWidgets('voucher category and journal clicks $width dark=$dark', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 1100);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
        final store = LocalEntityStore(db);
        store.put(
          type: 'company',
          id: 'a',
          payload: {'id': 'a', 'local_only': true},
        );
        store.put(
          type: 'currency',
          id: 'YER',
          payload: {'code': 'YER', 'minor_unit': 0},
        );
        seedDefaultChart(store, companyId: 'a');
        AgentAccounts.seed(store, 'a');
        DeliveryCategories.upsert(
          store,
          'a',
          nameAr: 'Category 1',
          feeMinor: 500,
          currency: 'YER',
        );
        final c = ProviderContainer(
          overrides: [
            localDatabaseProvider.overrideWith((ref) async => db),
            sessionProvider.overrideWith(OwnerSession.new),
          ],
        );
        await c.read(sessionProvider.future);
        c.read(selectedCompanyProvider.notifier).select('a');
        addTearDown(() {
          c.dispose();
          db.close();
        });
        final boundary = GlobalKey();
        Widget host(Widget child) => UncontrolledProviderScope(
          container: c,
          child: RepaintBoundary(
            key: boundary,
            child: MaterialApp(
              theme: dark ? AppTheme.dark : AppTheme.light,
              locale: const Locale('ar'),
              supportedLocales: const [Locale('ar')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(width == 390 ? 1.3 : 1),
                ),
                child: child!,
              ),
              home: child,
            ),
          ),
        );
        Future<void> shot(String name) async {
          final out = Platform.environment['QUALITY_EVIDENCE_DIR'];
          if (out == null) return;
          await tester.runAsync(() async {
            final image =
                await (boundary.currentContext!.findRenderObject()!
                        as RenderRepaintBoundary)
                    .toImage();
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            File('$out/$name-${width.toInt()}-${dark ? 'dark' : 'light'}.png')
                .writeAsBytesSync(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }

        Future<void> click(Finder finder) async {
          await tester.ensureVisible(finder);
          await tester.pumpAndSettle();
          expect(finder.hitTestable(), findsOneWidget);
          await tester.tap(finder);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }

        await tester.pumpWidget(host(const ReceiptVoucherScreen()));
        await tester.pumpAndSettle();
        await click(find.byType(FloatingActionButton));
        await shot('voucher-dialog');
        await tester.enterText(find.byType(TextField).at(0), '3500');
        await tester.enterText(find.byType(TextField).at(1), 'عميل التحقق');
        await tester.enterText(find.byType(TextField).at(2), 'REF-3500');
        await click(find.widgetWithText(FilledButton, 'ترحيل السند'));
        expect(store.list('receipt_voucher'), hasLength(1));
        expect(store.list('receipt_voucher').single['amount_minor'], 3500);
        expect(tester.takeException(), isNull);
        await shot('voucher-saved');
        await tester.pumpWidget(host(const JournalEntriesScreen()));
        await tester.pumpAndSettle();
        await click(find.byType(ExpansionTile).first);
        expect(find.textContaining('عميل التحقق'), findsWidgets);
        await shot('journal-expanded');
        await tester.pumpWidget(host(const DeliveryCategoriesScreen()));
        await tester.pumpAndSettle();
        await click(find.byTooltip('تعديل الاسم والمبلغ').first);
        await tester.enterText(
          find.byType(TextFormField).first,
          'داخل المدينة',
        );
        // Currency picker is also a FormField; text controllers identify the amount.
        final amount = find
            .byWidgetPredicate(
              (w) => w is TextFormField && w.controller != null,
            )
            .last;
        await tester.enterText(amount, '750');
        await click(find.widgetWithText(FilledButton, 'حفظ'));
        expect(
          DeliveryCategories.list(
            store,
            'a',
          ).any((c) => c.nameAr == 'داخل المدينة' && c.feeMinor == 750),
          isTrue,
        );
        await shot('delivery-edited');
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
      });
    }
  }
}

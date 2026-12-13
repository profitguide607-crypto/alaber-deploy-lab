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
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/features/account/network_settings_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final family in ['NotoSansArabic', 'NotoSans']) {
      await (FontLoader(
        family,
      )..addFont(rootBundle.load('assets/fonts/$family-Regular.ttf'))).load();
    }
  });
  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets(
      'network mode taps persist real state at $width without overflow',
      (tester) async {
        tester.view.physicalSize = Size(width, 1100);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
        final c = ProviderContainer(
          overrides: [localDatabaseProvider.overrideWith((ref) async => db)],
        );
        addTearDown(() {
          c.dispose();
          db.close();
        });
        await c.read(networkSettingsProvider.notifier).waitUntilLoaded();
        final boundary = GlobalKey();
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: c,
            child: RepaintBoundary(
              key: boundary,
              child: MaterialApp(
                theme: AppTheme.light,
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
                home: const NetworkSettingsScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        for (final mode in [
          NetworkMode.hybrid,
          NetworkMode.onlineOnly,
          NetworkMode.offline,
        ]) {
          final tile = find.byWidgetPredicate(
            (w) => w is RadioListTile<NetworkMode> && w.value == mode,
          );
          await Scrollable.ensureVisible(tester.element(tile), alignment: 0.5);
          await tester.pumpAndSettle();
          expect(tile.hitTestable(), findsOneWidget);
          await tester.tap(tile);
          await tester.pumpAndSettle();
          expect(c.read(networkSettingsProvider).mode, mode);
          expect(db.appSetting('network_mode'), mode.name);
          expect(tester.takeException(), isNull);
        }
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
            File('$output/network-settings-${width.toInt()}.png')
                .writeAsBytesSync(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
      },
    );
  }
}

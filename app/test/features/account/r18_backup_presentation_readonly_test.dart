import 'package:app/features/account/backup_action_buttons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> mount(
    WidgetTester t,
    double width, {
    double scale = 1,
    bool enabled = true,
    VoidCallback? action,
  }) async {
    t.view.physicalSize = Size(width, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        builder: (_, child) => MediaQuery(
          data: MediaQueryData(
            size: Size(width, 1100),
            textScaler: TextScaler.linear(scale),
          ),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: child!,
          ),
        ),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(40),
            child: BackupActionButtons(
              enabled: enabled,
              onExport: action ?? () {},
              onImport: action ?? () {},
            ),
          ),
        ),
      ),
    );
    await t.pump();
  }

  for (final width in [320.0, 360.0, 480.0, 900.0]) {
    testWidgets('backup labels remain horizontal and fit at width $width', (
      t,
    ) async {
      await mount(t, width);
      expect(t.takeException(), isNull);
      final export = t.getRect(find.text('تصدير نسخة SQLite'));
      final import = t.getRect(find.text('استيراد نسخة SQLite'));
      expect(export.width, greaterThan(export.height));
      expect(import.width, greaterThan(import.height));
      if (width < 600) {
        expect(export.top, lessThan(import.top));
      } else {
        expect((export.top - import.top).abs(), lessThan(2));
      }
    });
  }
  testWidgets('large text scale stacks action buttons without overflow', (
    t,
  ) async {
    await mount(t, 900, scale: 2);
    expect(t.takeException(), isNull);
    expect(
      t.getTopLeft(find.text('تصدير نسخة SQLite')).dy,
      lessThan(t.getTopLeft(find.text('استيراد نسخة SQLite')).dy),
    );
  });
  testWidgets('disabled maintenance actions never invoke callbacks', (t) async {
    var calls = 0;
    await mount(
      t,
      360,
      enabled: false,
      action: () {
        calls++;
      },
    );
    for (final button in t.widgetList<OutlinedButton>(
      find.byType(OutlinedButton),
    )) {
      expect(button.onPressed, isNull);
    }
    expect(calls, 0);
  });
  testWidgets('enabled presentation actions invoke only supplied callbacks', (
    t,
  ) async {
    var calls = 0;
    await mount(
      t,
      360,
      action: () {
        calls++;
      },
    );
    await t.tap(find.text('تصدير نسخة SQLite'));
    await t.tap(find.text('استيراد نسخة SQLite'));
    expect(calls, 2);
  });
  testWidgets(
    'verified-import notice persists through time barrier and back until explicit acknowledgement',
    (t) async {
      var acknowledged = false;
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  await showVerifiedImportCompletion(context);
                  acknowledged = true;
                },
                child: const Text('Show notice'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Show notice'));
      await t.pumpAndSettle();
      expect(find.text('تم الاستيراد بنجاح'), findsOneWidget);
      await t.pump(const Duration(seconds: 30));
      expect(acknowledged, isFalse);
      await t.tapAt(const Offset(2, 2));
      await t.pump();
      expect(acknowledged, isFalse);
      await Navigator.of(t.element(find.byType(AlertDialog))).maybePop();
      await t.pump();
      expect(acknowledged, isFalse);
      await t.tap(find.text('موافق'));
      await t.pumpAndSettle();
      expect(acknowledged, isTrue);
      expect(find.byType(AlertDialog), findsNothing);
    },
  );
}

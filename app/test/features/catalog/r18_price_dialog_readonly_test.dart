import 'dart:async';

import 'package:app/features/catalog/catalog_price_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> open(
    WidgetTester t,
    Future<bool> Function(int) save, {
    bool Function()? current,
    double width = 900,
    double scale = 1,
  }) async {
    t.view.physicalSize = Size(width, 1700);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: child!,
          ),
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDialog<bool>(
                context: context,
                barrierDismissible: false,
                builder: (_) => CatalogPriceDialog(
                  initial: '1.00',
                  currency: 'YER',
                  minorUnit: 2,
                  isCurrent: current ?? () => true,
                  onPrice: save,
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
  }

  testWidgets(
    'price remains open through pending acknowledgement and blocks duplicate/back/cancel',
    (t) async {
      final done = Completer<bool>();
      var calls = 0;
      await open(t, (amount) {
        calls++;
        expect(amount, 100);
        return done.future;
      });
      await t.tap(find.text('Save'));
      await t.tap(find.text('Save'));
      await t.pump();
      expect(calls, 1);
      expect(find.byType(CatalogPriceDialog), findsOneWidget);
      expect(
        t
            .widget<TextButton>(find.widgetWithText(TextButton, 'Cancel'))
            .onPressed,
        isNull,
      );
      await t.binding.handlePopRoute();
      await t.pump();
      expect(find.byType(CatalogPriceDialog), findsOneWidget);
      done.complete(true);
      await t.pumpAndSettle();
      expect(find.byType(CatalogPriceDialog), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'unconfirmed price retains value and cannot resend within dialog',
    (t) async {
      var calls = 0;
      await open(t, (_) async {
        calls++;
        return false;
      });
      await t.enterText(find.byType(TextFormField), '12.34');
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(find.textContaining('لم يُتحقق من اعتماد السعر'), findsOneWidget);
      expect(
        t.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      expect(
        t.widget<TextFormField>(find.byType(TextFormField)).controller!.text,
        '12.34',
      );
      expect(calls, 1);
    },
  );
  testWidgets('late price after context replacement cannot close as saved', (
    t,
  ) async {
    var current = true;
    final done = Completer<bool>();
    await open(t, (_) => done.future, current: () => current);
    await t.tap(find.text('Save'));
    await t.pump();
    current = false;
    done.complete(true);
    await t.pumpAndSettle();
    expect(find.byType(CatalogPriceDialog), findsOneWidget);
    expect(find.textContaining('لم يُتحقق من اعتماد السعر'), findsOneWidget);
  });
  testWidgets('invalid amount cannot invoke price command', (t) async {
    var calls = 0;
    await open(t, (_) async {
      calls++;
      return true;
    });
    await t.enterText(find.byType(TextFormField), '1.001');
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(calls, 0);
    expect(find.byType(CatalogPriceDialog), findsOneWidget);
  });
  testWidgets('stale pre-submit context cannot invoke price command', (
    t,
  ) async {
    var calls = 0;
    await open(t, (_) async {
      calls++;
      return true;
    }, current: () => false);
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(calls, 0);
    expect(find.textContaining('تغير السياق'), findsOneWidget);
  });
  for (final width in [320.0, 360.0, 480.0]) {
    testWidgets('RTL $width at1.5x no overflow on uncertain price', (t) async {
      await open(t, (_) async => false, width: width, scale: 1.5);
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.byType(CatalogPriceDialog), findsOneWidget);
    });
  }
}

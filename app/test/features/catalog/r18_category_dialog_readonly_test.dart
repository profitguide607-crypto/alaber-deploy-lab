import 'dart:async';

import 'package:app/core/widgets/awaited_metadata_dialog.dart';
import 'package:app/features/catalog/catalog_category_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> open(
    WidgetTester t,
    Future<void> Function(Map<String, dynamic>) save, {
    bool Function()? current,
    double width = 900,
    double scale = 1,
  }) async {
    t.view.physicalSize = Size(width, 1800);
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
              onPressed: () {
                showCatalogCategoryDialog(
                  context,
                  isCurrent: current ?? () => true,
                  onSave: save,
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
  }

  Future<void> fill(WidgetTester t) async {
    final fields = find.byType(TextFormField);
    await t.enterText(fields.at(0), 'display-category');
    await t.enterText(fields.at(1), 'تصنيف للعرض');
    await t.enterText(fields.at(2), 'Display label');
  }

  testWidgets('validation alone cannot call persistence or close route', (
    t,
  ) async {
    var calls = 0;
    await open(t, (_) async {
      calls++;
    });
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(calls, 0);
    expect(find.byType(AwaitedMetadataDialog), findsOneWidget);
  });
  testWidgets(
    'pending submit remains open and single-submit until acknowledgement',
    (t) async {
      var calls = 0;
      final done = Completer<void>();
      Map<String, dynamic>? sent;
      await open(t, (data) {
        calls++;
        sent = data;
        return done.future;
      });
      await fill(t);
      await t.tap(find.text('Save'));
      await t.tap(find.text('Save'));
      await t.pump();
      expect(calls, 1);
      expect(sent, {
        'slug': 'display-category',
        'nameAr': 'تصنيف للعرض',
        'nameEn': 'Display label',
      });
      expect(find.byType(AwaitedMetadataDialog), findsOneWidget);
      expect(
        t
            .widget<TextButton>(find.widgetWithText(TextButton, 'إلغاء'))
            .onPressed,
        isNull,
      );
      await t.binding.handlePopRoute();
      await t.pump();
      expect(find.byType(AwaitedMetadataDialog), findsOneWidget);
      done.complete();
      await t.pumpAndSettle();
      expect(find.byType(AwaitedMetadataDialog), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('lost response retains inputs and disables a fresh-key retry', (
    t,
  ) async {
    var calls = 0;
    await open(t, (_) async {
      calls++;
      throw TimeoutException('callback');
    });
    await fill(t);
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(find.textContaining('لم يُتحقق من اكتمال الحفظ'), findsOneWidget);
    expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    expect(
      t
          .widget<TextFormField>(find.byType(TextFormField).first)
          .controller!
          .text,
      'display-category',
    );
    expect(calls, 1);
  });
  testWidgets('replaced context before submit sends nothing', (t) async {
    var current = true, calls = 0;
    await open(t, (_) async {
      calls++;
    }, current: () => current);
    await fill(t);
    current = false;
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(calls, 0);
    expect(find.textContaining('تغير السياق'), findsOneWidget);
  });
  testWidgets('late success after context switch cannot close as successful', (
    t,
  ) async {
    var current = true;
    final done = Completer<void>();
    await open(t, (_) => done.future, current: () => current);
    await fill(t);
    await t.tap(find.text('Save'));
    await t.pump();
    current = false;
    done.complete();
    await t.pumpAndSettle();
    expect(find.byType(AwaitedMetadataDialog), findsOneWidget);
    expect(find.textContaining('لم يُتحقق من اكتمال الحفظ'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  for (final width in [320.0, 360.0, 480.0]) {
    testWidgets(
      'RTL category metadata remains horizontal at width $width and 1.5x',
      (t) async {
        await open(t, (_) async {}, width: width, scale: 1.5);
        await fill(t);
        await t.ensureVisible(find.text('Save'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(find.byType(AwaitedMetadataDialog), findsOneWidget);
      },
    );
  }
  testWidgets('DTO field lengths are bounded before submission', (t) async {
    await open(t, (_) async {});
    final fields = t.widgetList<TextField>(find.byType(TextField)).toList();
    expect(fields.map((f) => f.maxLength), [80, 120, 120]);
  });
}

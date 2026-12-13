import 'dart:async';

import 'package:app/features/company/category_editor_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> open(
    WidgetTester tester,
    Future<void> Function(String, String?) save, {
    bool Function()? current,
    double width = 900,
  }) async {
    tester.view.physicalSize = Size(width, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDialog<bool>(
                context: context,
                barrierDismissible: false,
                builder: (_) => CategoryEditorDialog(
                  row: const {'id': 'display-only', 'name_ar': 'Display'},
                  isCurrent: current ?? () => true,
                  onSave: save,
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets('awaits callback and blocks duplicate submit cancel and back', (
    tester,
  ) async {
    final done = Completer<void>();
    var calls = 0;
    await open(tester, (_, _) {
      calls++;
      return done.future;
    });
    final button = find.widgetWithText(FilledButton, 'حفظ');
    await tester.tap(button);
    await tester.tap(button);
    await tester.pump();
    expect(calls, 1);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'إلغاء'))
          .onPressed,
      isNull,
    );
    await Navigator.of(tester.element(find.byType(CategoryEditorDialog)))
        .maybePop();
    await tester.pump();
    expect(find.byType(AlertDialog), findsOneWidget);
    done.complete();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });
  testWidgets('invalid draft cannot call save', (tester) async {
    var calls = 0;
    await open(tester, (_, _) async {
      calls++;
    });
    await tester.enterText(find.byKey(const ValueKey('category-name')), ' ');
    await tester.tap(find.widgetWithText(FilledButton, 'حفظ'));
    await tester.pump();
    expect(calls, 0);
    expect(find.text('اسم التصنيف مطلوب'), findsOneWidget);
  });
  testWidgets('changed context before submit does not save', (tester) async {
    var calls = 0;
    await open(tester, (_, _) async {
      calls++;
    }, current: () => false);
    await tester.tap(find.widgetWithText(FilledButton, 'حفظ'));
    await tester.pump();
    expect(calls, 0);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
  });
  testWidgets('late context change cannot report confirmed save or resubmit', (
    tester,
  ) async {
    final done = Completer<void>();
    var current = true;
    var calls = 0;
    await open(tester, (_, _) {
      calls++;
      return done.future;
    }, current: () => current);
    await tester.tap(find.widgetWithText(FilledButton, 'حفظ'));
    await tester.pump();
    current = false;
    done.complete();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.textContaining('لم يُعتمد اكتمال الحفظ'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(calls, 1);
  });
  testWidgets('failure retains edited inputs and hides raw errors', (
    tester,
  ) async {
    await open(tester, (_, _) async {
      throw StateError('RAW_PRIVATE_DETAIL');
    });
    await tester.enterText(
      find.byKey(const ValueKey('category-name')),
      'Changed display',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'حفظ'));
    await tester.pumpAndSettle();
    expect(find.text('Changed display'), findsOneWidget);
    expect(find.textContaining('RAW_PRIVATE_DETAIL'), findsNothing);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
  });
  testWidgets('dirty cancellation asks before discarding', (tester) async {
    await open(tester, (_, _) async {});
    await tester.enterText(
      find.byKey(const ValueKey('category-name')),
      'Changed display',
    );
    await tester.tap(find.widgetWithText(TextButton, 'إلغاء'));
    await tester.pumpAndSettle();
    expect(find.text('Unsaved changes'), findsOneWidget);
    await tester.tap(find.text('Stay'));
    await tester.pumpAndSettle();
    expect(find.byType(CategoryEditorDialog), findsOneWidget);
  });
  testWidgets('callback completion after unmount is ignored safely', (
    tester,
  ) async {
    final done = Completer<void>();
    await open(tester, (_, _) => done.future);
    await tester.tap(find.widgetWithText(FilledButton, 'حفظ'));
    await tester.pump();
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    done.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
  testWidgets('narrow RTL layout has no overflow', (tester) async {
    await open(tester, (_, _) async {}, width: 360);
    final context = tester.element(find.byType(CategoryEditorDialog));
    // The production controls retain directional layout; no fixed-width row.
    expect(MediaQuery.sizeOf(context).width, 360);
    expect(tester.takeException(), isNull);
  });
}

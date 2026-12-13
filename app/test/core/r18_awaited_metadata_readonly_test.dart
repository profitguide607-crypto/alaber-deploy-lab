import 'dart:async';

import 'package:app/core/widgets/awaited_metadata_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> open(
    WidgetTester tester,
    Future<void> Function(Map<String, dynamic>) callback, {
    bool Function()? current,
    double width = 900,
    VoidCallback? failure,
  }) async {
    tester.view.physicalSize = Size(width, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final form = GlobalKey<FormState>();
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
                builder: (_) => AwaitedMetadataDialog(
                  title: 'Metadata draft',
                  formKey: form,
                  isCurrent: current ?? () => true,
                  onSave: callback,
                  onFailure: failure,
                  saveLabel: 'Save draft',
                  prepare: () => {'display': 'only'},
                  content: TextFormField(
                    key: const ValueKey('field'),
                    validator: (v) =>
                        v?.trim().isEmpty ?? true ? 'Required' : null,
                  ),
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

  Future<void> valid(WidgetTester t) =>
      t.enterText(find.byKey(const ValueKey('field')), 'Display-only');
  testWidgets('pending submission blocks duplicate cancel input and back', (
    t,
  ) async {
    final done = Completer<void>();
    var calls = 0;
    await open(t, (_) {
      calls++;
      return done.future;
    });
    await valid(t);
    await t.tap(find.text('Save draft'));
    await t.tap(find.text('Save draft'));
    await t.pump();
    expect(calls, 1);
    expect(
      t
          .widget<AbsorbPointer>(
            find
                .descendant(
                  of: find.byType(AwaitedMetadataDialog),
                  matching: find.byType(AbsorbPointer),
                )
                .first,
          )
          .absorbing,
      isTrue,
    );
    expect(
      t.widget<TextButton>(find.widgetWithText(TextButton, 'إلغاء')).onPressed,
      isNull,
    );
    await Navigator.of(t.element(find.byType(AwaitedMetadataDialog)))
        .maybePop();
    await t.pump();
    expect(find.byType(AlertDialog), findsOneWidget);
    done.complete();
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });
  testWidgets('invalid input never invokes metadata callback', (t) async {
    var calls = 0;
    await open(t, (_) async {
      calls++;
    });
    await t.tap(find.text('Save draft'));
    await t.pump();
    expect(calls, 0);
  });
  testWidgets('stale before submit never reaches callback', (t) async {
    var calls = 0;
    await open(t, (_) async {
      calls++;
    }, current: () => false);
    await valid(t);
    await t.tap(find.text('Save draft'));
    await t.pump();
    expect(calls, 0);
    expect(find.textContaining('تغير السياق'), findsOneWidget);
  });
  testWidgets('stale after completion cannot close or submit a fresh key', (
    t,
  ) async {
    var current = true;
    final done = Completer<void>();
    await open(t, (_) => done.future, current: () => current);
    await valid(t);
    await t.tap(find.text('Save draft'));
    await t.pump();
    current = false;
    done.complete();
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
  });
  testWidgets(
    'failure retains input hides raw error and notifies caller once',
    (t) async {
      var failures = 0;
      await open(
        t,
        (_) async {
          throw StateError('PRIVATE_RAW_DETAIL');
        },
        failure: () {
          failures++;
        },
      );
      await valid(t);
      await t.tap(find.text('Save draft'));
      await t.pumpAndSettle();
      expect(find.text('Display-only'), findsOneWidget);
      expect(find.textContaining('PRIVATE_RAW_DETAIL'), findsNothing);
      expect(failures, 1);
      expect(
        t.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
    },
  );
  testWidgets('dirty back asks before discarding', (t) async {
    await open(t, (_) async {});
    await valid(t);
    await t.tap(find.text('إلغاء'));
    await t.pumpAndSettle();
    expect(find.text('Unsaved changes'), findsOneWidget);
    await t.tap(find.text('Stay'));
    await t.pumpAndSettle();
    expect(find.byType(AwaitedMetadataDialog), findsOneWidget);
  });
  testWidgets('unmount safely ignores pending callback completion', (t) async {
    final done = Completer<void>();
    await open(t, (_) => done.future);
    await valid(t);
    await t.tap(find.text('Save draft'));
    await t.pump();
    await t.pumpWidget(const MaterialApp(home: SizedBox()));
    done.complete();
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });
  testWidgets('narrow RTL draft has no overflow', (t) async {
    await open(t, (_) async {}, width: 360);
    await valid(t);
    expect(t.takeException(), isNull);
  });
}

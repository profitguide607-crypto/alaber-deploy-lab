import 'dart:async';

import 'package:app/features/account/company_create_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Presentation callbacks only; existing company repository is never invoked.
void main() {
  Future<void> open(
    WidgetTester tester,
    Future<Map<String, dynamic>> Function(Map<String, String>) callback, {
    bool Function()? current,
    double width = 900,
  }) async {
    tester.view.physicalSize = Size(width, 1100);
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
              onPressed: () => showDialog<Map<String, dynamic>>(
                context: context,
                barrierDismissible: false,
                builder: (_) => CompanyCreateDialog(
                  isCurrent: current ?? () => true,
                  onSave: callback,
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

  Future<void> fill(WidgetTester tester) async {
    await tester.enterText(
      find.byKey(const ValueKey('company-ar')),
      'Display Arabic',
    );
    await tester.enterText(
      find.byKey(const ValueKey('company-en')),
      'Display English',
    );
    await tester.enterText(
      find.byKey(const ValueKey('company-currency')),
      'yer',
    );
  }

  Map<String, dynamic> response(Map<String, String> data) => {
    'id': 'presentation-only',
    'name_ar': data['nameAr'],
    'name_en': data['nameEn'],
    'currency': data['currency'],
    'local_only': true,
  };
  testWidgets('no assumed currency and invalid draft cannot reach callback', (
    tester,
  ) async {
    var calls = 0;
    await open(tester, (data) async {
      calls++;
      return response(data);
    });
    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('company-currency')))
          .controller!
          .text,
      isEmpty,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Save locally'));
    await tester.pump();
    expect(calls, 0);
    expect(find.byType(CompanyCreateDialog), findsOneWidget);
  });
  testWidgets('one submit waits for acknowledged result before closing', (
    tester,
  ) async {
    final done = Completer<Map<String, dynamic>>();
    var calls = 0;
    Map<String, String>? submitted;
    await open(tester, (data) {
      calls++;
      submitted = data;
      return done.future;
    });
    await fill(tester);
    final button = find.widgetWithText(FilledButton, 'Save locally');
    await tester.tap(button);
    await tester.tap(button);
    await tester.pump();
    expect(calls, 1);
    expect(submitted!['currency'], 'YER');
    expect(find.byType(CompanyCreateDialog), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Cancel'))
          .onPressed,
      isNull,
    );
    await Navigator.of(tester.element(find.byType(CompanyCreateDialog)))
        .maybePop();
    await tester.pump();
    expect(find.byType(CompanyCreateDialog), findsOneWidget);
    done.complete(response(submitted!));
    await tester.pumpAndSettle();
    expect(find.byType(CompanyCreateDialog), findsNothing);
  });
  testWidgets(
    'failure retains draft suppresses raw detail and blocks fresh create',
    (tester) async {
      var calls = 0;
      await open(tester, (_) async {
        calls++;
        throw StateError('PRIVATE_RAW_DETAIL');
      });
      await fill(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Save locally'));
      await tester.pumpAndSettle();
      expect(find.text('Display English'), findsOneWidget);
      expect(
        find.textContaining('Save completion was not verified'),
        findsOneWidget,
      );
      expect(find.textContaining('PRIVATE_RAW_DETAIL'), findsNothing);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      expect(calls, 1);
    },
  );
  testWidgets('context changed before save cannot reach repository boundary', (
    tester,
  ) async {
    var calls = 0;
    await open(tester, (data) async {
      calls++;
      return response(data);
    }, current: () => false);
    await fill(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Save locally'));
    await tester.pump();
    expect(calls, 0);
    expect(find.textContaining('workspace changed'), findsOneWidget);
  });
  testWidgets(
    'context changed after result prevents success and repeat submit',
    (tester) async {
      var current = true;
      final done = Completer<Map<String, dynamic>>();
      Map<String, String>? data;
      await open(tester, (draft) {
        data = draft;
        return done.future;
      }, current: () => current);
      await fill(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Save locally'));
      await tester.pump();
      current = false;
      done.complete(response(data!));
      await tester.pumpAndSettle();
      expect(find.byType(CompanyCreateDialog), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
    },
  );
  testWidgets('malformed acknowledgement is not successful local creation', (
    tester,
  ) async {
    await open(
      tester,
      (_) async => {'id': 'presentation-only', 'local_only': false},
    );
    await fill(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Save locally'));
    await tester.pumpAndSettle();
    expect(find.byType(CompanyCreateDialog), findsOneWidget);
    expect(
      find.textContaining('Save completion was not verified'),
      findsOneWidget,
    );
  });
  testWidgets('dirty close asks before discarding the company draft', (
    tester,
  ) async {
    await open(tester, (data) async => response(data));
    await fill(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Unsaved changes'), findsOneWidget);
    await tester.tap(find.text('Stay'));
    await tester.pumpAndSettle();
    expect(find.byType(CompanyCreateDialog), findsOneWidget);
  });
  testWidgets('pending completion after unmount is safe', (tester) async {
    final done = Completer<Map<String, dynamic>>();
    await open(tester, (_) => done.future);
    await fill(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Save locally'));
    await tester.pump();
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    done.complete({});
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
  testWidgets('narrow RTL form fits without overflow', (tester) async {
    await open(tester, (data) async => response(data), width: 360);
    await fill(tester);
    expect(tester.takeException(), isNull);
  });
}

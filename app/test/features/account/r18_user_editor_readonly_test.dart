import 'dart:async';

import 'package:app/features/account/local_user_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> open(
    WidgetTester tester,
    Future<void> Function(Map<String, dynamic>) persist,
  ) async {
    tester.view.physicalSize = const Size(1000, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showLocalUserEditor(
                context,
                user: {
                  'id': 'ui-only',
                  'email': 'ui@example.invalid',
                  'display_name': 'Existing user',
                },
                initialPermissions: {},
                onSave: persist,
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

  Future<void> save(WidgetTester tester) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final button = find.widgetWithText(FilledButton, 'Save locally');
    await Scrollable.ensureVisible(tester.element(button), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pump();
  }

  testWidgets(
    'existing user editor closes only after the repository callback completes',
    (tester) async {
      final completion = Completer<void>();
      var attempts = 0;
      await open(tester, (input) {
        attempts++;
        return completion.future;
      });
      await save(tester);
      expect(attempts, 1);
      expect(find.text('Saving…'), findsOneWidget);
      expect(find.byType(BottomSheet), findsOneWidget);
      completion.complete();
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'failure keeps form values without exposing raw credential-bearing errors',
    (tester) async {
      var attempts = 0;
      await open(tester, (input) async {
        attempts++;
        throw StateError('private-password-must-not-appear');
      });
      await save(tester);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.textContaining('Save was not confirmed.'), findsOneWidget);
      expect(
        find.textContaining('private-password-must-not-appear'),
        findsNothing,
      );
      expect(
        find.byWidgetPredicate(
          (w) => w is TextField && w.controller?.text == 'Existing user',
        ),
        findsOneWidget,
      );
      expect(attempts, 1);
    },
  );

  testWidgets('validation prevents the callback for invalid input', (
    tester,
  ) async {
    var attempts = 0;
    await open(tester, (_) async {
      attempts++;
    });
    final name = find.byWidgetPredicate(
      (w) => w is TextField && w.controller?.text == 'Existing user',
    );
    await tester.ensureVisible(name);
    await tester.enterText(name, '');
    await save(tester);
    expect(attempts, 0);
    expect(find.byType(BottomSheet), findsOneWidget);
  });

  testWidgets(
    'role template permissions can be added and removed before saving',
    (tester) async {
      Map<String, dynamic>? received;
      await open(tester, (input) async => received = input);
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('مدير مالي').last);
      await tester.pumpAndSettle();
      Future<void> toggle(String label, bool initial) async {
        final tile = find.widgetWithText(CheckboxListTile, label);
        expect(tester.widget<CheckboxListTile>(tile).value, initial);
        await tester.ensureVisible(tile);
        await tester.tap(tile);
        await tester.pumpAndSettle();
      }

      await toggle('Record payments', true);
      await toggle('Smart assistant screen', false);
      await save(tester);
      await tester.pumpAndSettle();
      expect(received?['role_label'], 'مدير مالي');
      expect(
        received?['permissions'],
        containsAll(['reports:read', 'screen:assistant']),
      );
      expect(received?['permissions'], isNot(contains('payments:write')));
    },
  );

  testWidgets(
    'editing display name does not silently add a role or permission',
    (tester) async {
      Map<String, dynamic>? received;
      await open(tester, (input) async {
        received = input;
      });
      final name = find.byWidgetPredicate(
        (w) => w is TextField && w.controller?.text == 'Existing user',
      );
      await tester.ensureVisible(name);
      await tester.enterText(name, 'Changed display');
      await save(tester);
      await tester.pumpAndSettle();
      expect(received?['name'], 'Changed display');
      expect(received?['permissions'], isEmpty);
      expect(received?['role_label'], isNull);
      expect(received?['password'], '');
    },
  );
  testWidgets(
    'phone-only device-customer editor hides staff templates and password fallback',
    (tester) async {
      Map<String, dynamic>? saved;
      tester.view.physicalSize = const Size(1000, 2200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                child: const Text('Open customer'),
                onPressed: () => showLocalUserEditor(
                  context,
                  user: {
                    'id': 'local-account:customer',
                    'email': '',
                    'display_name': 'Customer',
                  },
                  initialPermissions: {'catalog:read'},
                  onSave: (input) async {
                    saved = input;
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open customer'));
      await tester.pumpAndSettle();
      expect(find.byType(DropdownButtonFormField<String>), findsNothing);
      expect(
        find.byWidgetPredicate((w) => w is TextField && w.obscureText),
        findsNothing,
      );
      await save(tester);
      await tester.pumpAndSettle();
      expect(saved?['permissions'], ['catalog:read']);
      expect(saved?['password'], '');
      expect(saved?['role_label'], isNull);
      expect(find.byType(BottomSheet), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}

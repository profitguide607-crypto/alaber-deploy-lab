import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/routing/unsaved_changes_guard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('AlABER theme exposes brand tokens and Material 3', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: Text('AlABER')),
      ),
    );
    expect(find.text('AlABER'), findsOneWidget);
    expect(Theme.of(tester.element(find.text('AlABER'))).useMaterial3, isTrue);
    expect(AppTheme.light.extensions[AberTokens], isA<AberTokens>());
  });

  testWidgets('unsaved guard blocks navigation until the user chooses leave', (
    tester,
  ) async {
    final controller = UnsavedChangesController()..markDirty();
    var navigated = false;
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: UnsavedChangesHost(
          onPop: () {},
          child: UnsavedChangesScope(
            controller: controller,
            child: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => UnsavedChangesHost.of(context).runIfSafe(
                    context,
                    () => navigated = true,
                  ),
                  child: const Text('Navigate'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Navigate'));
    await tester.pumpAndSettle();
    expect(navigated, isFalse);
    expect(find.text('Unsaved changes'), findsOneWidget);

    await tester.tap(find.text('Stay'));
    await tester.pumpAndSettle();
    expect(navigated, isFalse);

    await tester.tap(find.text('Navigate'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(navigated, isTrue);
  });

  testWidgets('clean guard permits navigation without a confirmation dialog', (
    tester,
  ) async {
    final controller = UnsavedChangesController();
    var navigated = false;
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: UnsavedChangesHost(
          onPop: () {},
          child: UnsavedChangesScope(
            controller: controller,
            child: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => UnsavedChangesHost.of(context).runIfSafe(
                    context,
                    () => navigated = true,
                  ),
                  child: const Text('Navigate'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Navigate'));
    await tester.pumpAndSettle();
    expect(navigated, isTrue);
    expect(find.text('Unsaved changes'), findsNothing);
  });
}

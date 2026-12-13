import 'package:app/core/widgets/save_feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('existing row starts clean and a new record starts dirty', () {
    final c = SaveFeedbackController();
    addTearDown(c.dispose);
    c.load('existing');
    expect(c.phase, SavePhase.clean);
    expect(c.begin(), isFalse);
    c.load('blank', newRecord: true);
    expect(c.phase, SavePhase.dirty);
    expect(c.canSave, isTrue);
  });

  test('reverting to the exact saved snapshot removes dirty status', () {
    final c = SaveFeedbackController()..load('original');
    addTearDown(c.dispose);
    c.edit('changed');
    expect(c.dirty, isTrue);
    c.edit('original');
    expect(c.phase, SavePhase.clean);
    expect(c.canSave, isFalse);
  });

  test('validation and tap do not imply persistence or green success', () {
    final c = SaveFeedbackController()..load('a');
    addTearDown(c.dispose);
    c.edit('b');
    expect(c.begin(), isTrue);
    expect(c.phase, SavePhase.saving);
    expect(c.begin(), isFalse);
    c.succeed();
    expect(c.phase, SavePhase.saved);
    expect(c.canSave, isFalse);
  });

  test('failure preserves the draft and allows explicit retry', () {
    final c = SaveFeedbackController()..load('a');
    addTearDown(c.dispose);
    c.edit('b');
    c.begin();
    c.fail();
    expect(c.phase, SavePhase.failed);
    expect(c.dirty, isTrue);
    expect(c.begin(), isTrue);
    expect(c.phase, SavePhase.saving);
  });

  test('late programmatic edit is not acknowledged as saved', () {
    final c = SaveFeedbackController()..load('a');
    addTearDown(c.dispose);
    c.edit('submitted');
    c.begin();
    c.edit('later image upload');
    c.succeed();
    expect(c.phase, SavePhase.dirty);
    expect(c.canSave, isTrue);
    c.edit('submitted');
    expect(c.phase, SavePhase.clean);
  });

  test('loading another row cannot reset an in-flight operation', () {
    final c = SaveFeedbackController()..load('a', newRecord: true);
    addTearDown(c.dispose);
    c.begin();
    c.load('b');
    expect(c.busy, isTrue);
    expect(c.begin(), isFalse);
  });

  test('success called without a write in flight cannot claim success', () {
    final c = SaveFeedbackController()..load('a');
    addTearDown(c.dispose);
    c.succeed();
    expect(c.phase, SavePhase.clean);
  });

  testWidgets('green success becomes white without a second write', (
    tester,
  ) async {
    final c = SaveFeedbackController()..load('a', newRecord: true);
    addTearDown(c.dispose);
    c.begin();
    c.succeed();
    await tester.pump(const Duration(milliseconds: 1999));
    expect(c.phase, SavePhase.saved);
    await tester.pump(const Duration(milliseconds: 2));
    expect(c.phase, SavePhase.clean);
    expect(c.canSave, isFalse);
  });

  testWidgets('old success timer cannot erase a newer unsaved edit', (
    tester,
  ) async {
    final c = SaveFeedbackController()..load('a', newRecord: true);
    addTearDown(c.dispose);
    c.begin();
    c.succeed();
    c.edit('new unsaved edit');
    await tester.pump(const Duration(seconds: 3));
    expect(c.phase, SavePhase.dirty);
  });

  testWidgets('loading another row cancels the previous green flash', (
    tester,
  ) async {
    final c = SaveFeedbackController()..load('a', newRecord: true);
    addTearDown(c.dispose);
    c.begin();
    c.succeed();
    c.load('next', newRecord: true);
    await tester.pump(const Duration(seconds: 3));
    expect(c.phase, SavePhase.dirty);
  });

  testWidgets('dispose cancels pending success transitions', (tester) async {
    final c = SaveFeedbackController()..load('a', newRecord: true);
    var notifications = 0;
    c.addListener(() => notifications++);
    c.begin();
    c.succeed();
    final atDispose = notifications;
    c.dispose();
    await tester.pump(const Duration(seconds: 3));
    expect(notifications, atDispose);
  });

  testWidgets('button is red, busy-neutral, green then white and accessible', (
    tester,
  ) async {
    final c = SaveFeedbackController()..load('a', newRecord: true);
    addTearDown(c.dispose);
    var writes = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SaveFeedbackButton(
            controller: c,
            onSave: () {
              if (c.begin()) writes++;
            },
          ),
        ),
      ),
    );
    Color? background() {
      final b = tester.widget<FilledButton>(find.byType(FilledButton));
      return b.style!.backgroundColor!.resolve({});
    }

    expect(background(), Colors.red.shade700);
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(find.text('Saving…'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(background(), Colors.white);
    expect(writes, 1);
    c.succeed();
    await tester.pump();
    expect(background(), Colors.green.shade800);
    expect(find.text('Saved'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(background(), Colors.white);
    expect(writes, 1);
  });

  testWidgets('failure has retry text and never displays saved state', (
    tester,
  ) async {
    final c = SaveFeedbackController()..load('a', newRecord: true);
    addTearDown(c.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SaveFeedbackButton(controller: c, onSave: () {}),
        ),
      ),
    );
    c.begin();
    c.fail();
    await tester.pump();
    expect(find.text('Retry save'), findsOneWidget);
    expect(find.text('Saved'), findsNothing);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
  });

  testWidgets('caller authorization can disable dirty button', (tester) async {
    final c = SaveFeedbackController()..load('a', newRecord: true);
    addTearDown(c.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: SaveFeedbackButton(
          controller: c,
          enabled: false,
          onSave: () => fail('must not save'),
        ),
      ),
    );
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
  });
}

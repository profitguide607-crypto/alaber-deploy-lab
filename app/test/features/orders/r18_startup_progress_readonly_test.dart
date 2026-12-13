import 'package:app/core/session/session_startup_progress.dart';
import 'package:app/features/auth/session_startup_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('startup stages contain no identity or authentication result', () {
    final progress = SessionStartupProgress();
    final ticket = progress.begin(SessionStartupStep.workspace);
    expect(progress.step, SessionStartupStep.workspace);
    expect(progress.startedAt, isNotNull);
    progress.mark(ticket, SessionStartupStep.localIdentity);
    expect(progress.step, SessionStartupStep.localIdentity);
    progress.dispose();
  });
  test(
    'late progress from an old generation cannot overwrite a new attempt',
    () {
      final progress = SessionStartupProgress();
      final old = progress.begin(SessionStartupStep.workspace);
      final current = progress.begin(SessionStartupStep.verifyingCredentials);
      progress.mark(old, SessionStartupStep.ready);
      expect(progress.step, SessionStartupStep.verifyingCredentials);
      progress.mark(current, SessionStartupStep.failed);
      expect(progress.step, SessionStartupStep.failed);
      progress.dispose();
    },
  );
  test(
    'disposed progress ignores late callbacks without retrying anything',
    () {
      final progress = SessionStartupProgress();
      final ticket = progress.begin(SessionStartupStep.workspace);
      progress.dispose();
      progress.mark(ticket, SessionStartupStep.ready);
      expect(progress.step, SessionStartupStep.workspace);
      expect(progress.begin(SessionStartupStep.ready), -1);
    },
  );
  testWidgets(
    'panel shows neutral progress and explicit failure without revealing internal stages',
    (tester) async {
      final progress = SessionStartupProgress();
      final ticket = progress.begin(SessionStartupStep.localIdentity);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SessionStartupPanel(progress: progress, arabic: true),
          ),
        ),
      );
      expect(
        find.byKey(const ValueKey('session-startup-stage')),
        findsOneWidget,
      );
      expect(find.text('جارٍ الدخول…'), findsOneWidget);
      expect(find.textContaining('الهوية المحلية'), findsNothing);
      progress.mark(ticket, SessionStartupStep.workspace);
      await tester.pump();
      expect(find.text('جارٍ الدخول…'), findsOneWidget);
      expect(find.textContaining('مساحة العمل'), findsNothing);
      progress.mark(ticket, SessionStartupStep.failed);
      await tester.pump();
      expect(find.text('تعذر الدخول'), findsOneWidget);
      expect(find.text('جارٍ الدخول…'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      progress.dispose();
    },
  );
}

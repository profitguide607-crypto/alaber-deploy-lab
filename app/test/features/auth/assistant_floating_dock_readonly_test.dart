import 'package:app/modules/assistant/domain/assistant_appearance.dart';
import 'package:app/modules/assistant/domain/assistant_intent.dart';
import 'package:app/modules/assistant/presentation/assistant_avatar.dart';
import 'package:app/modules/assistant/presentation/assistant_floating_dock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final direction in TextDirection.values) {
    for (final width in [320.0, 390.0, 900.0, 1300.0]) {
      testWidgets(
        '$width $direction drag clamps to safe bands and never opens chat',
        (tester) async {
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          var value = const AssistantAppearance();
          var opened = 0, writes = 0;
          late StateSetter update;
          await tester.pumpWidget(
            MaterialApp(
              home: Directionality(
                textDirection: direction,
                child: StatefulBuilder(
                  builder: (context, setState) {
                    update = setState;
                    return Scaffold(
                      body: AssistantFloatingDock(
                        appearance: value,
                        onSave: (next) {
                          writes++;
                          update(() => value = next);
                          return true;
                        },
                        onOpen: () => opened++,
                        tooltip: 'Assistant',
                        avatar: const AssistantAvatar(),
                        child: const SizedBox.expand(),
                      ),
                    );
                  },
                ),
              ),
            ),
          );
          final hit = find.byKey(const Key('assistant-floating-hit-target'));
          expect(find.byType(FloatingActionButton), findsOneWidget);
          await tester.drag(hit, const Offset(-2000, -2000));
          await tester.pumpAndSettle();
          expect(opened, 0);
          expect(writes, 1);
          expect(value.x, 0);
          expect(value.y, 0);
          var rect = tester.getRect(hit);
          expect(rect.top, greaterThanOrEqualTo(72));
          expect(
            rect.left,
            greaterThanOrEqualTo(
              direction == TextDirection.ltr && width >= 600
                  ? (width >= 1200 ? 280 : 120)
                  : 8,
            ),
          );
          await tester.drag(hit, const Offset(3000, 3000));
          await tester.pumpAndSettle();
          expect(opened, 0);
          expect(writes, 2);
          rect = tester.getRect(hit);
          expect(rect.bottom, lessThanOrEqualTo(844 - 128));
          expect(
            rect.right,
            lessThanOrEqualTo(
              width -
                  (direction == TextDirection.rtl && width >= 600
                      ? (width >= 1200 ? 280 : 120)
                      : 8),
            ),
          );
          await tester.tap(hit);
          await tester.pump();
          expect(opened, 1);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'keyboard and cutouts constrain the target without rewriting stored fractions',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var writes = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(390, 844),
              viewInsets: EdgeInsets.only(bottom: 320),
              viewPadding: EdgeInsets.fromLTRB(12, 40, 12, 24),
            ),
            child: Scaffold(
              body: AssistantFloatingDock(
                appearance: const AssistantAppearance(),
                onSave: (_) {
                  writes++;
                  return true;
                },
                onOpen: () {},
                tooltip: 'Assistant',
                avatar: const AssistantAvatar(),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
      final rect = tester.getRect(
        find.byKey(const Key('assistant-floating-hit-target')),
      );
      expect(rect.bottom, lessThanOrEqualTo(844 - 320 - 16));
      expect(rect.top, greaterThanOrEqualTo(104));
      expect(writes, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'too-short keyboard viewport hides only the dock not application content',
    (tester) async {
      tester.view.physicalSize = const Size(390, 200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AssistantFloatingDock(
              appearance: const AssistantAppearance(),
              onSave: (_) => true,
              onOpen: () {},
              tooltip: 'Assistant',
              avatar: const AssistantAvatar(),
              child: const Text('App content'),
            ),
          ),
        ),
      );
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.text('App content'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'long-press options minimize with a 48px touch target and reset',
    (tester) async {
      var value = const AssistantAppearance(persona: AssistantPersona.merchant);
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, update) => Scaffold(
              body: AssistantFloatingDock(
                appearance: value,
                onSave: (next) {
                  update(() => value = next);
                  return true;
                },
                onOpen: () {},
                tooltip: 'Assistant',
                avatar: const AssistantAvatar(),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
      final hit = find.byKey(const Key('assistant-floating-hit-target'));
      Future<void> option(String id) async {
        await tester.longPress(hit);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey('assistant-dock-$id')));
        await tester.pumpAndSettle();
      }

      await option('size');
      expect(value.minimized, true);
      expect(tester.getSize(hit), const Size(48, 48));
      await option('left');
      expect(value.x, 0);
      await option('up');
      expect(value.y, .75);
      await option('reset');
      expect(value.x, 1);
      expect(value.y, 1);
      expect(value.minimized, false);
      expect(value.persona, AssistantPersona.merchant);
      expect(tester.getSize(hit), const Size(56, 56));
    },
  );

  testWidgets(
    'failed persistence returns to original position without claiming saved',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AssistantFloatingDock(
              appearance: const AssistantAppearance(),
              onSave: (_) => false,
              onOpen: () {},
              tooltip: 'Assistant',
              avatar: const AssistantAvatar(),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
      final hit = find.byKey(const Key('assistant-floating-hit-target'));
      final original = tester.getRect(hit);
      await tester.drag(hit, const Offset(-200, -100));
      await tester.pumpAndSettle();
      expect(tester.getRect(hit), original);
      expect(find.textContaining('was not saved'), findsOneWidget);
    },
  );

  for (final persona in AssistantPersona.values) {
    for (final expression in AssistantExpression.values) {
      testWidgets(
        'bundled avatar ${persona.name}:${expression.name} respects reduced motion',
        (tester) async {
          await tester.pumpWidget(
            MaterialApp(
              home: MediaQuery(
                data: const MediaQueryData(disableAnimations: true),
                child: Scaffold(
                  body: AssistantAvatar(
                    persona: persona,
                    expression: expression,
                  ),
                ),
              ),
            ),
          );
          expect(
            find.byKey(ValueKey('${persona.name}:${expression.name}')),
            findsOneWidget,
          );
          expect(
            tester
                .widget<AnimatedSwitcher>(find.byType(AnimatedSwitcher))
                .duration,
            Duration.zero,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}

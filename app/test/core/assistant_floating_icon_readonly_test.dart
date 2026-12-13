import 'package:app/modules/assistant/domain/assistant_appearance.dart';
import 'package:app/modules/assistant/domain/assistant_intent.dart';
import 'package:app/modules/assistant/presentation/assistant_floating_dock.dart';
import 'package:app/modules/assistant/presentation/assistant_glyph.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The dock must be a free 2D control: any direction, any resting spot, no
/// forced corner, and it must never swallow a tap meant for what is behind it.
void main() {
  late AssistantAppearance value;
  late int saves;

  Widget host() => MaterialApp(
    home: StatefulBuilder(
      builder: (context, update) => Scaffold(
        body: AssistantFloatingDock(
          appearance: value,
          onSave: (next) {
            saves++;
            update(() => value = next);
            return true;
          },
          avatar: const SizedBox.shrink(),
          tooltip: 'مساعدك الذكي',
          onOpen: () {},
          child: Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: ElevatedButton(
                key: const Key('behind-control'),
                onPressed: () {},
                child: const Text('خلف الأيقونة'),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  setUp(() {
    value = const AssistantAppearance(x: .5, y: .5);
    saves = 0;
  });

  testWidgets('drag moves the icon diagonally and keeps the free position', (
    t,
  ) async {
    await t.pumpWidget(host());
    await t.pumpAndSettle();
    final dock = find.byKey(const Key('assistant-floating-hit-target'));
    final before = t.getCenter(dock);
    await t.drag(dock, const Offset(-90, -140));
    await t.pumpAndSettle();
    expect(saves, 1, reason: 'a real drag must persist once');
    expect(value.x, lessThan(.5), reason: 'leftward travel must be kept');
    expect(value.y, lessThan(.5), reason: 'upward travel must be kept');
    expect(value.x, isNot(0), reason: 'no snap to the left edge');
    expect(value.y, isNot(0), reason: 'no snap to the top edge');
    final after = t.getCenter(dock);
    expect(after.dx, lessThan(before.dx));
    expect(after.dy, lessThan(before.dy));
  });

  testWidgets('down-right drag is kept too, with no forced corner', (t) async {
    await t.pumpWidget(host());
    await t.pumpAndSettle();
    await t.drag(
      find.byKey(const Key('assistant-floating-hit-target')),
      const Offset(70, 90),
    );
    await t.pumpAndSettle();
    expect(saves, 1);
    expect(value.x, greaterThan(.5));
    expect(value.y, greaterThan(.5));
    expect(value.x, isNot(1));
    expect(value.y, isNot(1));
  });

  testWidgets('a control beside the icon still receives its tap', (t) async {
    var taps = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AssistantFloatingDock(
            appearance: const AssistantAppearance(x: .92, y: .08),
            onSave: (_) => true,
            avatar: const SizedBox.shrink(),
            tooltip: 'مساعدك الذكي',
            onOpen: () {},
            child: Align(
              alignment: Alignment.topLeft,
              child: TextButton(
                key: const Key('near-control'),
                onPressed: () => taps++,
                child: const Text('زر قريب'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('near-control')));
    expect(taps, 1);
  });

  testWidgets('a nudge under the threshold is not persisted as a move', (
    t,
  ) async {
    await t.pumpWidget(host());
    await t.pumpAndSettle();
    final gesture = await t.startGesture(
      t.getCenter(find.byKey(const Key('assistant-floating-hit-target'))),
    );
    await gesture.moveBy(const Offset(1, 1));
    await gesture.up();
    await t.pumpAndSettle();
    expect(saves, 0);
  });

  testWidgets('long press offers hiding the icon for the session', (t) async {
    t.view.physicalSize = const Size(390, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(host());
    await t.pumpAndSettle();
    await t.longPress(find.byKey(const Key('assistant-floating-hit-target')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('assistant-dock-hide')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('assistant-dock-hide')));
    await t.pumpAndSettle();
    expect(
      find.byKey(const Key('assistant-floating-hit-target')),
      findsNothing,
    );
    expect(find.byKey(const Key('behind-control')), findsOneWidget);
  });

  test('each persona maps to its own commerce glyph', () {
    final kinds = {
      for (final p in AssistantPersona.values) assistantGlyphFor(p),
    };
    expect(kinds.length, AssistantPersona.values.length);
    expect(
      assistantGlyphFor(AssistantPersona.sales),
      AssistantGlyphKind.basket,
    );
    expect(
      assistantGlyphFor(AssistantPersona.customerService),
      AssistantGlyphKind.headset,
    );
    expect(
      assistantGlyphFor(AssistantPersona.merchant),
      AssistantGlyphKind.storefront,
    );
    expect(
      assistantGlyphFor(AssistantPersona.personal),
      AssistantGlyphKind.sparkle,
    );
  });

  test('every glyph label exists in both languages', () {
    for (final kind in AssistantGlyphKind.values) {
      expect(assistantGlyphLabel(kind, ar: true).trim(), isNotEmpty);
      expect(assistantGlyphLabel(kind, ar: false).trim(), isNotEmpty);
    }
  });
}

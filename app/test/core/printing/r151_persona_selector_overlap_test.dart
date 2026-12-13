import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/modules/assistant/domain/assistant_contracts.dart';
import 'package:app/modules/assistant/domain/assistant_intent.dart' show AssistantPersona;
import 'package:app/modules/assistant/infrastructure/local_assistant_service.dart';
import 'package:app/modules/assistant/presentation/local_assistant_chat.dart';
import 'package:app/modules/assistant/infrastructure/assistant_appearance_store.dart';

import 'r30_assistant_chat_widget_readonly_test.dart' as fixture;

class CartService extends fixture.WidgetService {
  @override
  AssistantScope get scope => AssistantScope(
    user: 'u',
    company: 'c',
    warehouse: null,
    permissions: {'catalog:read', 'orders:read', 'screen:cart'},
  );
}

/// R151 regression: the collapsed persona selector must never paint its
/// two-line option over the status line below (device screenshot evidence).
void main() {
  Future<void> mount(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          assistantAppearanceScopeProvider.overrideWithValue(null),
          localAssistantServiceProvider.overrideWith(
            (_) async => CartService(),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData.dark(),
          home: MediaQuery(
            data: const MediaQueryData(size: Size(390, 844)),
            child: const Scaffold(
              body: LocalAssistantChat(screenPath: '/cart'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('collapsed persona selector stays above the status line', (
    tester,
  ) async {
    await mount(tester);

    final selector = find.byType(DropdownButtonFormField<AssistantPersona>);
    expect(selector, findsOneWidget);

    // The default status line is present and readable.
    final status = find.text('Ask about your store or contact customer care');
    expect(status, findsOneWidget);

    // Structural fix: the collapsed field renders the title only — the
    // persona description row must not exist inside the closed selector.
    expect(
      find.descendant(
        of: selector,
        matching: find.text('Questions and support'),
      ),
      findsNothing,
    );

    // Geometric proof: no vertical intersection between the selector bounds
    // and the status line bounds on a narrow phone viewport.
    final selectorRect = tester.getRect(selector);
    final statusRect = tester.getRect(status);
    expect(statusRect.top, greaterThanOrEqualTo(selectorRect.bottom));

    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('opening the menu keeps the full two-line option rows', (
    tester,
  ) async {
    await mount(tester);
    await tester.tap(find.byType(DropdownButtonFormField<AssistantPersona>));
    await tester.pumpAndSettle();
    // Full options (with descriptions) live in the expanded menu only.
    expect(find.text('Questions and support'), findsWidgets);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

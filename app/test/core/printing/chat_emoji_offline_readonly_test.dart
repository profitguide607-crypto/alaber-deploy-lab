import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/modules/assistant/chat_engine/presentation/chat_engine_view.dart';
import 'package:app/modules/messaging/domain/messaging_models.dart';

import 'r34_chat_engine_widget_test.dart' show EngineFixture;

void main() {
  testWidgets(
    'quick emoji controls use the packaged font without system fallback',
    (tester) async {
      final repo = EngineFixture();
      await tester.pumpWidget(
        MaterialApp(
          home: ChatEngineView(
            repo: repo,
            room: const ChatRoom('room', 'محادثة محلية', 'support', 'active'),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      for (final value in ['❤️', '👍', '😂', '😊', '🙏', '🎉']) {
        final label = tester.widget<Text>(find.text(value));
        expect(label.style?.fontFamily, 'ChatEmoji', reason: value);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'composer and stored emoji messages use a bundled glyph fallback',
    (tester) async {
      final repo = EngineFixture();
      await tester.pumpWidget(
        MaterialApp(
          home: ChatEngineView(
            repo: repo,
            room: const ChatRoom('room', 'محادثة محلية', 'support', 'active'),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        tester
            .widget<TextField>(find.byType(TextField).last)
            .style
            ?.fontFamilyFallback,
        contains('ChatEmoji'),
      );
      await tester.enterText(find.byType(TextField).last, '👍');
      await tester.tap(find.byTooltip('إرسال الرسالة'));
      await tester.pumpAndSettle();
      final stored = find.byWidgetPredicate(
        (w) => w is SelectableText && w.data == '👍',
      );
      expect(stored, findsOneWidget);
      expect(
        tester.widget<SelectableText>(stored).style?.fontFamilyFallback,
        contains('ChatEmoji'),
      );
      expect(repo.records.single['body'], '👍');
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

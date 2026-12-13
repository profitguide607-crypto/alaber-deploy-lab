import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/modules/messaging/domain/messaging_models.dart';
import 'package:app/modules/messaging/infrastructure/messaging_provider.dart';
import 'package:app/modules/messaging/presentation/messaging_screen.dart';

import 'r34_chat_engine_widget_test.dart' show EngineFixture;

void main() {
  testWidgets('real inbox button opens the existing assistant-room contract', (
    tester,
  ) async {
    final repo = InboxFixture();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          messagingProvider.overrideWith((ref) async => repo),
          sessionProvider.overrideWith(InboxSession.new),
        ],
        child: const MaterialApp(home: MessagingScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byTooltip('محادثة المساعد المحفوظة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(repo.endpoint, 'assistant-room');
    expect(find.text('مساعد المتجر'), findsWidgets);
    expect(find.byTooltip('إرسال الرسالة'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class InboxFixture extends EngineFixture {
  bool created = false;
  String? endpoint;
  @override
  Future<List<ChatRoom>> rooms() async => created
      ? [const ChatRoom('room', 'مساعد المتجر', 'assistant', 'active')]
      : [];
  @override
  Future<dynamic> engine(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? data,
  }) {
    if (!path.contains('/')) {
      endpoint = path;
      if (path != 'assistant-room') throw StateError('Unknown engine endpoint');
      created = true;
      return Future.value({'id': 'room'});
    }
    return super.engine(path, method: method, data: data);
  }
}

class InboxSession extends SessionController {
  @override
  Future<SessionUser?> build() async => const SessionUser(
    id: 'owner',
    email: '',
    isLocalAdmin: true,
    isLocalOnly: true,
  );
}

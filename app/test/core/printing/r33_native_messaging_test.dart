import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:app/modules/assistant/domain/assistant_intent.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/modules/messaging/domain/messaging_models.dart';
import 'package:app/modules/messaging/infrastructure/messaging_provider.dart';
import 'package:app/modules/messaging/presentation/conversation_view.dart';
import 'package:app/modules/messaging/presentation/messaging_screen.dart';

class MessagesFixture implements MessagingPort {
  @override
  String get user => 'self';
  @override
  bool valid = true;
  @override
  bool get local => true;
  @override
  bool get canManage => true;
  bool failSend = false;
  final sent = <String>[];
  final keys = <String>[];
  final rows = <ChatMessage>[];
  @override
  Future<List<ChatMessage>> messages(String room) async => [...rows];
  @override
  Future<void> send(String room, String body, String nonce) async {
    keys.add(nonce);
    if (failSend) throw StateError('internal_identifier_not_for_UI');
    sent.add(body);
    rows.add(ChatMessage(nonce, user, body, '2026-11-10T12:00:00Z', true));
  }

  @override
  Future<List<ChatRoom>> rooms() async => [
    const ChatRoom('internal-room-key', 'دعم المتجر', 'support', 'active'),
    const ChatRoom(
      'internal-invite-key',
      'مجموعة المتابعة',
      'group',
      'invited',
    ),
  ];
  @override
  Future<List<ChatPerson>> agents() async => [
    const ChatPerson('internal-agent-key', 'خدمة المتجر', phone: '777000000'),
  ];
  @override
  Future<List<ChatPerson>> candidates() => agents();
  @override
  Future<String> create(
    String title,
    String kind,
    List<String> invitees,
  ) async => 'internal-room-key';
  @override
  Future<void> accept(String room) async {}
  @override
  Future<void> leave(String room) async {}
  @override
  Future<void> label(String room, String value) async {}
  @override
  Future<void> enroll(
    String user,
    String name,
    String phone,
    bool active,
  ) async {}
}

void main() {
  test(
    'remote transport rejects public HTTP and stale actor without fallback',
    () async {
      final port = RemoteMessaging(
        Dio(BaseOptions(baseUrl: 'http://invalid.example/v1')),
        'self',
        'a',
        () => true,
        false,
      );
      await expectLater(port.rooms(), throwsStateError);
      final stale = RemoteMessaging(
        Dio(BaseOptions(baseUrl: 'https://invalid.example/v1')),
        'self',
        'a',
        () => false,
        false,
      );
      await expectLater(stale.rooms(), throwsStateError);
    },
  );
  for (final text in [
    'حولني إلى مندوب',
    'أريد خدمة العملاء',
    'customer service',
    'مراسلة الدعم',
  ]) {
    test('explicit human contact is not misclassified as product $text', () {
      expect(assistantIntent(text), AssistantIntent.handoff);
    });
  }
  for (final bad in ['', '   ', 'a\u0000b', 'a\u202eb', 'a\u2066b']) {
    test('rejects unsafe chat input ${bad.codeUnits}', () {
      expect(() => chatText(bad), throwsStateError);
    });
  }
  test('message length and Arabic plain text contracts', () {
    expect(chatText(' مرحبًا بالمتجر '), 'مرحبًا بالمتجر');
    expect(() => chatText('a' * 4001), throwsStateError);
    expect(chatText('<script>alert(1)</script>'), '<script>alert(1)</script>');
  });
  Future<void> mount(WidgetTester tester, MessagesFixture repo) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: ConversationView(
            repo: repo,
            room: const ChatRoom(
              'internal-room-key',
              'دعم المتجر',
              'support',
              'active',
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  for (final width in [320.0, 390.0, 900.0]) {
    testWidgets('real composer interaction and local receipt at width $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      final repo = MessagesFixture();
      await mount(tester, repo);
      await tester.enterText(find.byType(TextField), 'مرحبًا، أحتاج مساعدة');
      await tester.tap(find.byTooltip('إرسال الرسالة'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(repo.sent, ['مرحبًا، أحتاج مساعدة']);
      expect(find.text('مرحبًا، أحتاج مساعدة'), findsOneWidget);
      expect(
        find.textContaining('لم تُرسل الرسائل إلى جهاز آخر'),
        findsOneWidget,
      );
      expect(find.textContaining('internal-room-key'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }
  testWidgets('failed send preserves draft and nonce without exposing errors', (
    tester,
  ) async {
    final repo = MessagesFixture()..failSend = true;
    await mount(tester, repo);
    await tester.enterText(find.byType(TextField), 'احتفظ بهذه الرسالة');
    await tester.tap(find.byTooltip('إرسال الرسالة'));
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'احتفظ بهذه الرسالة',
    );
    expect(find.textContaining('internal_identifier'), findsNothing);
    repo.failSend = false;
    await tester.tap(find.byTooltip('إرسال الرسالة'));
    await tester.pump();
    expect(repo.keys.length, 2);
    expect(repo.keys[0], repo.keys[1]);
    expect(repo.sent.length, 1);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('scope change clears messages, draft and send capability', (
    tester,
  ) async {
    final repo = MessagesFixture();
    repo.rows.add(
      const ChatMessage('internal', 'other', 'رسالة خاصة', '2026-11-10', true),
    );
    await mount(tester, repo);
    await tester.enterText(find.byType(TextField), 'مسودة خاصة');
    repo.valid = false;
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('رسالة خاصة'), findsNothing);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, '');
    expect(field.enabled, false);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'support directory search finds published number without technical ids',
    (tester) async {
      final repo = MessagesFixture();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [messagingProvider.overrideWith((_) async => repo)],
          child: const MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: MessagingScreen(supportFirst: true),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('خدمة المتجر'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '777000000');
      await tester.pump();
      expect(find.text('خدمة المتجر'), findsOneWidget);
      expect(find.textContaining('internal-agent-key'), findsNothing);
      await tester.enterText(find.byType(TextField), 'غير موجود');
      await tester.pump();
      expect(find.text('خدمة المتجر'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );
}

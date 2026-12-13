import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/modules/assistant/chat_engine/domain/chat_engine_contract.dart';
import 'package:app/modules/assistant/chat_engine/presentation/chat_engine_view.dart';
import 'package:app/modules/messaging/domain/messaging_models.dart';

import 'r33_native_messaging_test.dart' show MessagesFixture;

class EngineFixture extends MessagesFixture implements ChatEngineTransport {
  final prefs = <String, dynamic>{
    'theme': 'rose',
    'muted': false,
    'sound': false,
  };
  final records = <Map<String, dynamic>>[];
  final requests = <String>[];
  @override
  Future<dynamic> engine(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? data,
  }) async {
    requests.add('$method $path');
    if (path.endsWith('preferences')) {
      if (data != null) prefs.addAll(data);
      return Map<String, dynamic>.from(prefs);
    }
    if (path.endsWith('history')) {
      return records.map((r) => Map<String, dynamic>.from(r)).toList();
    }
    if (path.endsWith('send')) {
      records.add({
        'id': 'm${records.length}',
        'sender': 'self',
        'sender_type': 'customer',
        'body': data!['body'],
        'message_type': 'text',
        'status': 'sent',
        'created_at': '2026-11-10T12:00:00Z',
        'is_archived': true,
        'is_deleted': false,
        'reactions': [],
        if (data['reply_to_id'] != null) 'reply_to_id': data['reply_to_id'],
      });
      return {'stored': true};
    }
    if (path.endsWith('summary')) {
      return {
        'summary': 'ملخص محدود',
        'suggestion': 'أراجع طلبك وأوافيك بالمعلومة المعتمدة.',
      };
    }
    if (path.contains('/react/')) return {'saved': true};
    return {};
  }

  @override
  Future<Stream<Map<String, dynamic>>> connectEngine(String room) async =>
      const Stream.empty();
  @override
  void typingEngine(String room, bool active) {}
  @override
  Future<void> disconnectEngine() async {}
}

void main() {
  Future<void> mount(WidgetTester tester, EngineFixture repo) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: ChatEngineView(
            repo: repo,
            room: const ChatRoom('room', 'خدمة العملاء', 'support', 'active'),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('saved message body has a readable semantic label', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    try {
      final repo = EngineFixture();
      repo.records.add({
        'id': 'accessible-message',
        'sender': 'other',
        'sender_name': 'فريق الدعم',
        'body': 'نص رسالة محفوظة قابل للقراءة',
        'status': 'sent',
        'message_type': 'text',
        'reactions': [],
      });
      await mount(tester, repo);
      expect(
        find.bySemanticsLabel('نص رسالة محفوظة قابل للقراءة'),
        findsOneWidget,
      );
      expect(find.text('نص رسالة محفوظة قابل للقراءة'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    } finally {
      handle.dispose();
    }
  });

  for (final width in [320.0, 390.0, 900.0]) {
    testWidgets(
      'archive engine real composer at width $width without fabricated delivery',
      (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        final repo = EngineFixture();
        await mount(tester, repo);
        await tester.enterText(find.byType(TextField).last, 'استفسار تجاري');
        await tester.tap(find.byTooltip('إرسال الرسالة'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(repo.records.single['body'], 'استفسار تجاري');
        expect(find.text('استفسار تجاري'), findsOneWidget);
        expect(find.byIcon(Icons.done_all), findsNothing);
        expect(find.textContaining('على هذا الجهاز'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );
  }
  testWidgets('themes and mute are independent of message archival', (
    tester,
  ) async {
    final repo = EngineFixture();
    await mount(tester, repo);
    await tester.tap(find.byTooltip('إعدادات المحادثة'));
    await tester.pumpAndSettle();
    for (final name in chatThemes.values) {
      expect(find.text(name), findsOneWidget);
    }
    await tester.tap(find.text('نعناعي'));
    await tester.pump();
    expect(repo.prefs['theme'], 'mint');
    expect(find.text('حذف الرسالة'), findsNothing);
    expect(find.text('حذف للجميع'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('summary suggestion only inserts a draft, never auto sends', (
    tester,
  ) async {
    final repo = EngineFixture();
    await mount(tester, repo);
    await tester.tap(find.byTooltip('ملخص واقتراح رد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إدراج للمراجعة دون إرسال'));
    await tester.pumpAndSettle();
    expect(repo.records, isEmpty);
    expect(
      tester.widget<TextField>(find.byType(TextField).last).controller!.text,
      'أراجع طلبك وأوافيك بالمعلومة المعتمدة.',
    );
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('scope revocation clears visible history and composer', (
    tester,
  ) async {
    final repo = EngineFixture();
    repo.records.add({
      'id': 'private',
      'sender': 'other',
      'body': 'محتوى خاص',
      'status': 'sent',
      'reactions': [],
    });
    await mount(tester, repo);
    await tester.enterText(find.byType(TextField).last, 'مسودة خاصة');
    repo.valid = false;
    await tester.pump(const Duration(seconds: 9));
    expect(find.text('محتوى خاص'), findsNothing);
    expect(
      tester.widget<TextField>(find.byType(TextField).last).enabled,
      false,
    );
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'no technical message ids or fabricated online status displayed',
    (tester) async {
      final repo = EngineFixture();
      repo.records.add({
        'id': 'SECRET_RECORD_ID',
        'sender': 'other',
        'body': 'رسالة مقروءة من السجل',
        'sender_name': 'فريق الدعم',
        'status': 'sent',
        'reactions': [],
      });
      await mount(tester, repo);
      expect(find.textContaining('SECRET_RECORD_ID'), findsNothing);
      expect(find.text('متصل الآن'), findsNothing);
      expect(find.text('آخر ظهور'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
}

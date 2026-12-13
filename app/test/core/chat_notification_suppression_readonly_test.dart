import 'package:app/modules/assistant/chat_engine/infrastructure/chat_local_notifications.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <MethodCall>[];
  setUp(() {
    calls.clear();
    ChatLocalNotifications.openRoom = null;
    ChatLocalNotifications.unread.value = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          calls.add(call);
          return null;
        });
  });
  tearDown(() {
    ChatLocalNotifications.openRoom = null;
    ChatLocalNotifications.unread.value = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });
  test('muted room creates neither unread count nor system sound', () async {
    await ChatLocalNotifications.incoming(
      room: 'a',
      sender: 'sender',
      text: 'private preview',
      muted: true,
      sound: true,
    );
    expect(ChatLocalNotifications.unread.value, 0);
    expect(calls, isEmpty);
  });
  test('open room creates neither unread count nor system sound', () async {
    ChatLocalNotifications.openRoom = 'a';
    await ChatLocalNotifications.incoming(
      room: 'a',
      sender: 'sender',
      text: 'private preview',
      muted: false,
      sound: true,
    );
    expect(ChatLocalNotifications.unread.value, 0);
    expect(calls, isEmpty);
  });
}

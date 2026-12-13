import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../domain/chat_engine_contract.dart';

class ChatLocalNotifications {
  static final plugin = FlutterLocalNotificationsPlugin();
  static bool initialized = false;
  static String? openRoom;
  static final unread = ValueNotifier<int>(0);
  static Future<void> initialize() async {
    if (initialized || kIsWeb) return;
    try {
      await plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
      );
      initialized = true;
    } catch (_) {}
  }

  static Future<void> requestPermission() async {
    await initialize();
    await plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
  }

  static Future<void> incoming({
    required String room,
    required String sender,
    required String text,
    required bool muted,
    required bool sound,
  }) async {
    if (openRoom == room || muted) return;
    unread.value++;
    if (sound) await SystemSound.play(SystemSoundType.click);
    await initialize();
    if (!initialized) return;
    final preview = String.fromCharCodes(text.runes.take(30));
    await plugin.show(
      id: room.hashCode & 0x7fffffff,
      title: sender,
      body: preview,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          chatNotificationChannel,
          'محادثات AlABER',
          channelDescription: 'إشعارات الدردشة المحلية فقط',
          importance: Importance.high,
          priority: Priority.high,
          playSound: sound,
          sound: sound
              ? const RawResourceAndroidNotificationSound('alaber_chat')
              : null,
        ),
        iOS: DarwinNotificationDetails(presentSound: sound),
      ),
    );
  }
}

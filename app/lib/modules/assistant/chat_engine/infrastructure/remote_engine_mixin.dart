import 'chat_local_notifications.dart';

import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../domain/chat_engine_contract.dart';

mixin RemoteEngineMixin implements ChatEngineTransport {
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? data,
  });
  bool get valid;
  String get user;
  Uri get engineBase;
  WebSocketChannel? _channel;
  int _lastTypingAt = 0;
  StreamController<Map<String, dynamic>>? _events;
  StreamSubscription<dynamic>? _socketSubscription;
  @override
  Future<dynamic> engine(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? data,
  }) => request('/engine/$path', method: method, data: data);
  @override
  Future<Stream<Map<String, dynamic>>> connectEngine(String room) async {
    await disconnectEngine();
    final ticket = Map<String, dynamic>.from(
      await engine('ticket', method: 'POST') as Map,
    );
    if (!valid) throw StateError('chat_scope_changed');
    final base = engineBase;
    if (base.scheme != 'https' &&
        !['127.0.0.1', 'localhost', '::1'].contains(base.host)) {
      throw StateError('chat_tls_required');
    }
    final uri = base
        .resolve('/v1/chat/socket')
        .replace(
          scheme: base.scheme == 'https' ? 'wss' : 'ws',
          queryParameters: {'ticket': '${ticket['ticket']}'},
        );
    final channel = WebSocketChannel.connect(uri);
    _channel = channel;
    final events = StreamController<Map<String, dynamic>>.broadcast();
    _events = events;
    await channel.ready;
    if (!valid) {
      await disconnectEngine();
      throw StateError('chat_scope_changed');
    }
    channel.sink.add(jsonEncode({'type': 'subscribe', 'room': room}));
    _socketSubscription = channel.stream.listen(
      (raw) {
        if (!valid) {
          unawaited(disconnectEngine());
          return;
        }
        try {
          final event = Map<String, dynamic>.from(
            jsonDecode(raw as String) as Map,
          );
          if (event['type'] == 'message' &&
              event['sender_id'] != user &&
              event['room'] != ChatLocalNotifications.openRoom) {
            unawaited(_notify(event));
          }
          if (!events.isClosed) events.add(event);
        } catch (_) {
          if (!events.isClosed) events.add({'type': 'reconnect_required'});
        }
      },
      onError: (_) {
        if (!events.isClosed) events.add({'type': 'reconnect_required'});
      },
      onDone: () {
        if (!events.isClosed) events.add({'type': 'disconnected'});
      },
    );
    return events.stream;
  }

  Future<void> _notify(Map<String, dynamic> event) async {
    try {
      final prefs = Map<String, dynamic>.from(
        await engine('${Uri.encodeComponent('${event['room']}')}/preferences')
            as Map,
      );
      if (!valid) return;
      await ChatLocalNotifications.incoming(
        room: '${event['room']}',
        sender: 'رسالة في AlABER',
        text: '${event['preview'] ?? 'رسالة جديدة'}',
        muted: prefs['muted'] == true || prefs['muted'] == 1,
        sound: prefs['sound'] == true || prefs['sound'] == 1,
      );
    } catch (_) {}
  }

  @override
  void typingEngine(String room, bool active) {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (active && now - _lastTypingAt < 2000) return;
    _lastTypingAt = now;
    if (valid && _channel != null) {
      _channel!.sink.add(
        jsonEncode({'type': 'typing', 'room': room, 'active': active}),
      );
    }
  }

  @override
  Future<void> disconnectEngine() async {
    final channel = _channel,
        events = _events,
        subscription = _socketSubscription;
    _channel = null;
    _events = null;
    _socketSubscription = null;
    await subscription?.cancel();
    await channel?.sink.close();
    await events?.close();
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../messaging/domain/messaging_models.dart';
import '../domain/chat_engine_contract.dart';

class ChatEngineController extends ChangeNotifier with WidgetsBindingObserver {
  ChatEngineController(this.repo, this.room)
    : transport = repo as ChatEngineTransport {
    WidgetsBinding.instance.addObserver(this);
    unawaited(start());
  }
  final MessagingPort repo;
  final ChatRoom room;
  final ChatEngineTransport transport;
  final input = TextEditingController();
  List<Map<String, dynamic>> rows = [];
  Map<String, dynamic> preferences = {
    'theme': 'rose',
    'muted': false,
    'sound': true,
  };
  Map<String, dynamic>? reply;
  String? error, nonce, nonceBody, typingUser;
  List<String> smartReplies = [];
  bool sending = false,
      loading = false,
      closed = false,
      foreground = true,
      connected = false;
  int _generation = 0, _retry = 0;
  final Set<String> _readAcknowledged = {};
  bool _reading = false;
  Timer? _poll, _typing, _reconnect;
  StreamSubscription<Map<String, dynamic>>? _events;
  bool get live => !closed && repo.valid;
  String get path => Uri.encodeComponent(room.id);
  bool enabled(String key) => preferences[key] == true || preferences[key] == 1;
  void changed() {
    if (!closed) notifyListeners();
  }

  Future<void> start() async {
    try {
      preferences = Map<String, dynamic>.from(
        await transport.engine('$path/preferences') as Map,
      );
    } catch (_) {
      error = 'تعذر تحميل تفضيلات المحادثة.';
    }
    await refresh();
    if (!live) return;
    if (!repo.local) unawaited(connect());
    _poll = Timer.periodic(const Duration(seconds: 8), (_) {
      if (!repo.valid) {
        rows = [];
        smartReplies = [];
        input.clear();
        reply = null;
        unawaited(transport.disconnectEngine());
        changed();
      } else if (foreground) {
        unawaited(refresh());
      }
    });
  }

  Future<void> connect() async {
    if (!live || repo.local || !foreground) return;
    final generation = ++_generation;
    try {
      final stream = await transport.connectEngine(room.id);
      if (!live || generation != _generation) return;
      await _events?.cancel();
      connected = true;
      _retry = 0;
      _events = stream.listen((event) {
        if (!live) return;
        if (['disconnected', 'reconnect_required'].contains(event['type'])) {
          connected = false;
          changed();
          scheduleReconnect();
          return;
        }
        if (event['room'] != room.id) return;
        if (event['type'] == 'typing' && event['user'] != repo.user) {
          typingUser = event['active'] == true ? 'الطرف الآخر' : null;
          _typing?.cancel();
          _typing = Timer(const Duration(seconds: 4), () {
            typingUser = null;
            changed();
          });
          changed();
        } else if (event['type'] != 'typing') {
          unawaited(refresh());
        }
      });
      changed();
    } catch (_) {
      connected = false;
      changed();
      scheduleReconnect();
    }
  }

  void scheduleReconnect() {
    if (!live || !foreground) return;
    _reconnect?.cancel();
    final seconds = [1, 2, 4, 8, 16, 30][_retry.clamp(0, 5)];
    _retry++;
    _reconnect = Timer(Duration(seconds: seconds), () => unawaited(connect()));
  }

  Future<void> refresh() async {
    if (!live || loading) return;
    loading = true;
    try {
      final raw = await transport.engine('$path/history');
      if (!live) return;
      final next = (raw as List)
          .map((m) => Map<String, dynamic>.from(m as Map))
          .toList();
      final incoming =
          rows.isNotEmpty &&
          next.any(
            (m) =>
                m['sender'] != repo.user &&
                !rows.any((old) => old['id'] == m['id']),
          );
      rows = next;
      try {
        final smart = await transport.engine('$path/smart-replies');
        if (live && smart is Map) {
          smartReplies = (smart['replies'] as List? ?? [])
              .take(3)
              .map((e) => '$e')
              .toList();
        }
      } catch (_) {
        smartReplies = [];
      }
      if (!live) return;
      error = null;
      if (incoming && foreground && enabled('sound') && !enabled('muted')) {
        unawaited(SystemSound.play(SystemSoundType.click));
      }
      if (foreground && !repo.local) {
        final ids = rows
            .where((m) => m['sender'] != repo.user)
            .map((m) => '${m['id']}')
            .toList();
        if (ids.isNotEmpty) {
          await transport.engine(
            '$path/receipt',
            method: 'POST',
            data: {'ids': ids, 'read': false},
          );
        }
      }
    } catch (_) {
      if (live) error = 'تعذر تحديث الرسائل. لم تُرسل البيانات إلى قناة بديلة.';
    } finally {
      loading = false;
      if (!live) {
        rows = [];
        smartReplies = [];
        input.clear();
        reply = null;
      }
      changed();
    }
  }

  Future<void> send({
    String type = 'text',
    Map<String, dynamic> payload = const {},
    String? mediaId,
    String? forwardFrom,
  }) async {
    if (!live || sending) return;
    final body = input.text.trim();
    if (body.isEmpty) return;
    if (nonceBody != body) {
      nonce = DateTime.now().microsecondsSinceEpoch.toString();
      nonceBody = body;
    }
    sending = true;
    changed();
    try {
      if (room.kind == 'assistant' && type == 'text') {
        await transport.engine(
          '$path/ask',
          method: 'POST',
          data: {'text': body, 'nonce': nonce},
        );
      } else {
        await transport.engine(
          '$path/send',
          method: 'POST',
          data: {
            'body': body,
            'nonce': nonce,
            'message_type': type,
            'payload': payload,
            if (reply != null) 'reply_to_id': reply!['id'],
            'forwarded_from_id': ?forwardFrom,
            'media_id': ?mediaId,
          },
        );
      }
      if (!live) return;
      input.clear();
      reply = null;
      nonce = null;
      nonceBody = null;
      transport.typingEngine(room.id, false);
      if (enabled('sound') && !enabled('muted')) {
        unawaited(SystemSound.play(SystemSoundType.click));
      }
      await refresh();
    } catch (_) {
      if (live) error = 'لم تكتمل العملية. بقيت الرسالة في الحقل؛ أعد المحاولة دون تغييرها لتجنب التكرار.';
    } finally {
      sending = false;
      changed();
    }
  }

  Future<void> acknowledgeVisible(List<String> ids) async {
    if (!live || !foreground || repo.local || _reading) return;
    final unseen = ids
        .where((id) => !_readAcknowledged.contains(id))
        .take(100)
        .toList();
    if (unseen.isEmpty) return;
    _reading = true;
    try {
      await transport.engine(
        '$path/receipt',
        method: 'POST',
        data: {'ids': unseen, 'read': true},
      );
      if (live) _readAcknowledged.addAll(unseen);
    } catch (_) {
    } finally {
      _reading = false;
    }
  }

  void selectReply(Map<String, dynamic> message) {
    if (live) {
      reply = message;
      changed();
    }
  }

  Future<void> react(Map<String, dynamic> m, String emoji) async {
    try {
      await transport.engine(
        '$path/react/${Uri.encodeComponent('${m['id']}')}',
        method: 'POST',
        data: {'emoji': emoji},
      );
      await refresh();
    } catch (_) {
      error = 'تعذر حفظ التفاعل.';
      changed();
    }
  }

  Future<void> savePreferences(Map<String, dynamic> values) async {
    try {
      final result = await transport.engine(
        '$path/preferences',
        method: 'PUT',
        data: values,
      );
      if (!live) return;
      preferences = Map<String, dynamic>.from(result as Map);
      changed();
    } catch (_) {
      error = 'تعذر حفظ إعداد المحادثة.';
      changed();
    }
  }

  Future<Map<String, dynamic>?> summary() async {
    try {
      return Map<String, dynamic>.from(
        await transport.engine('$path/summary') as Map,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (!foreground) {
      connected = false;
      _generation++;
      _reconnect?.cancel();
      unawaited(transport.disconnectEngine());
    } else {
      unawaited(refresh());
      if (!repo.local) unawaited(connect());
    }
  }

  @override
  void dispose() {
    closed = true;
    _generation++;
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _typing?.cancel();
    _reconnect?.cancel();
    unawaited(_events?.cancel() ?? Future.value());
    unawaited(transport.disconnectEngine());
    input.dispose();
    rows = [];
    smartReplies = [];
    reply = null;
    super.dispose();
  }
}

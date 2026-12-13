import '../../../../features/auth/auth_repository.dart';
import 'local_group_operations.dart';
import '../domain/local_store_knowledge.dart';

import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../../../core/database/local_entity_store.dart';
import '../../../../core/database/local_database.dart';
import '../../../messaging/domain/messaging_models.dart';
import '../domain/chat_engine_contract.dart';

mixin LocalEngineMixin implements ChatEngineTransport {
  LocalEntityStore get store;
  String get company;
  String get user;
  bool get canManage;
  void check();
  Map<String, dynamic> room(String id, {bool invited = false});
  Future<T> Function<T>(Future<T> Function() work) get write;
  Future<List<ChatMessage>> messages(String room);
  Future<void> send(
    String room,
    String body,
    String nonce, {
    Map<String, dynamic> extra = const {},
  });
  void chatAudit(String action, String subject) {
    final all = store.listScoped('chat_audit', company)
      ..sort((a, b) => '${a['id']}'.compareTo('${b['id']}'));
    final previous = all.isEmpty ? '' : '${all.last['hash']}',
        id = DateTime.now().microsecondsSinceEpoch.toString();
    final data = {
      'id': id,
      'actor': user,
      'action': action,
      'subject': subject,
      'previous': previous,
    };
    store.put(
      type: 'chat_audit',
      id: id,
      scope: company,
      payload: {
        ...data,
        'hash': sha256.convert(utf8.encode(jsonEncode(data))).toString(),
      },
    );
  }

  @override
  Future<dynamic> engine(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? data,
  }) async {
    check();
    data ??= {};
    final parts = path.split('/'),
        id = parts.length > 1 ? Uri.decodeComponent(parts.first) : '',
        action = parts.last;
    if (action == 'assistant-room' && id.isEmpty) return localAssistantRoom();
    if (id.isNotEmpty) room(id, invited: action == 'preferences');
    final knowledge =
        store.getScoped('chat_store_knowledge', company, 'settings') ??
        <String, dynamic>{};
    if (action == 'knowledge') {
      if (method == 'PUT') {
        if (!canManage) throw StateError('denied');
        validateLocalKnowledge(data);
        if (jsonEncode(data).length > 12000) throw StateError('too_large');
        return write(() async {
          store.put(
            type: 'chat_store_knowledge',
            id: 'settings',
            scope: company,
            payload: data!,
          );
          return data;
        });
      }
      return knowledge;
    }
    if (action == 'ask') {
      final r = room(id);
      if (r['kind'] != 'assistant' || r['owner'] != user) {
        throw StateError('chat_assistant_denied');
      }
      final text = chatText('${data['text'] ?? ''}', max: 2000);
      final nonce = chatText('${data['nonce'] ?? ''}', max: 80);
      final request = sha256
          .convert(utf8.encode('$user\u0000$nonce'))
          .toString();
      // Send is idempotent; a retry also resumes a missing assistant response.
      await send(id, text, 'ask-$request');
      return write(() async {
        check();
        final current = room(id);
        final key = 'assistant-$request';
        final prior = store.getScoped('message_text', company, key);
        if (prior != null) return {'answer': prior['body'], 'replayed': true};
        final answer = '${localStoreAnswer(knowledge, text)['answer']}';
        final seq = ((current['seq'] as num?)?.toInt() ?? 0) + 1;
        store.database.transaction(() {
          store.put(
            type: 'message_text',
            id: key,
            scope: company,
            payload: {
              'id': key,
              'company_id': company,
              'room': id,
              'sender': 'assistant:$company',
              'sender_name': 'مساعد المتجر',
              'sender_type': 'assistant',
              'body': answer,
              'seq': seq,
              'message_type': 'text',
              'is_archived': true,
              'is_deleted': false,
              'receiver_ids': [user],
              'status': 'sent',
              'created_at': DateTime.now().toUtc().toIso8601String(),
            },
          );
          store.put(
            type: 'message_room',
            id: id,
            scope: company,
            payload: {...current, 'seq': seq},
          );
          chatAudit('assistant.reply.created', key);
        });
        return {'answer': answer, 'archived': true, 'replayed': false};
      });
    }
    if (action == 'group' || action == 'members') {
      final groups = LocalGroupOperations(
        store,
        company,
        user,
        canManage,
        room,
        chatAudit,
      );
      if (action == 'members') return groups.members(id);
      return write(() async {
        check();
        return groups.update(id, data!);
      });
    }
    if (action == 'smart-replies') {
      final rows = await messages(id);
      return {
        'replies': localSmartReplies(
          knowledge,
          rows.where((m) => m.sender != user).lastOrNull?.body ?? '',
        ),
        'auto_send': false,
      };
    }
    if (action == 'faq') {
      return localStoreAnswer(knowledge, '${data['query'] ?? ''}');
    }
    if (parts.contains('messages') &&
        ['DELETE', 'PATCH', 'PUT'].contains(method)) {
      await write(() async {
        chatAudit('message.change.denied', parts.last);
      });
      throw StateError(chatRetentionNotice);
    }
    if (action == 'preferences') {
      final key = id.isEmpty ? 'global' : id, scope = '$company:$user';
      if (method == 'PUT') {
        return write(() async {
          check();
          if (data!['hidden'] == true && !canManage) {
            throw StateError('chat_hidden_denied');
          }
          for (final e in data.entries) {
            if (![
              'theme',
              'muted',
              'sound',
              'pinned',
              'archived',
              'hidden',
            ].contains(e.key)) {
              throw StateError('chat_preference_invalid');
            }
            if (e.key == 'theme'
                ? !chatThemes.containsKey(e.value)
                : e.value is! bool) {
              throw StateError('chat_preference_invalid');
            }
          }
          final old = store.getScoped('chat_preferences', scope, key) ?? {};
          store.put(
            type: 'chat_preferences',
            id: key,
            scope: scope,
            payload: {...old, ...data},
          );
          chatAudit('preferences.updated', key);
          return {...old, ...data};
        });
      }
      return store.getScoped('chat_preferences', scope, key) ??
          {'theme': 'rose', 'muted': false, 'sound': true};
    }
    if (action == 'history') {
      final visible = await messages(id);
      final out = <Map<String, dynamic>>[];
      for (final message in visible) {
        final raw = store.getScoped('message_text', company, message.id)!;
        final reactions = store
            .listScoped('chat_reaction', company)
            .where((r) => r['message_id'] == message.id)
            .toList();
        out.add({
          ...raw,
          'message_type': raw['message_type'] ?? 'text',
          'payload': raw['payload'] ?? {},
          'status': 'sent',
          'is_archived': true,
          'is_deleted': false,
          'reactions': reactions,
        });
      }
      return out;
    }
    if (action == 'send') {
      final body = chatText('${data['body'] ?? ''}'),
          nonce = chatText('${data['nonce'] ?? ''}', max: 80),
          kind = '${data['message_type'] ?? 'text'}';
      if (!['text', 'product_card', 'location', 'contact'].contains(kind)) {
        throw StateError('chat_media_requires_local_server');
      }
      final extra = <String, dynamic>{'message_type': kind};
      if (data['reply_to_id'] != null) {
        final visible = await messages(id);
        if (!visible.any((m) => m.id == data!['reply_to_id'])) {
          throw StateError('chat_reply_invalid');
        }
        extra['reply_to_id'] = data['reply_to_id'];
      }
      if (data['forwarded_from_id'] != null) {
        final key = '${data['forwarded_from_id']}',
            raw = store.getScoped('message_text', company, key);
        if (raw == null) throw StateError('chat_forward_invalid');
        final visible = await messages('${raw['room']}');
        if (!visible.any((m) => m.id == key)) {
          throw StateError('chat_forward_invalid');
        }
        extra['forwarded_from_id'] = key;
      }
      final payload = Map<String, dynamic>.from(data['payload'] as Map? ?? {});
      if (jsonEncode(payload).length > 8192) {
        throw StateError('chat_payload_invalid');
      }
      if (kind == 'product_card') {
        final product = store.get('product', '${payload['product_id']}');
        if (product == null ||
            product['company_id'] != company ||
            product['published'] != true) {
          throw StateError('chat_product_invalid');
        }
        extra['payload'] = {
          'product_id': product['id'],
          'name': product['name'] ?? product['name_ar'],
        };
      }
      if (kind == 'location') {
        final lat = payload['latitude'], lon = payload['longitude'];
        if (lat is! num ||
            lon is! num ||
            !lat.isFinite ||
            !lon.isFinite ||
            lat.abs() > 90 ||
            lon.abs() > 180) {
          throw StateError('chat_location_invalid');
        }
        extra['payload'] = {'latitude': lat, 'longitude': lon};
      }
      if (kind == 'contact') {
        if (!RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch('${payload['phone']}')) {
          throw StateError('chat_contact_invalid');
        }
        extra['payload'] = {
          'name': chatText('${payload['name']}', max: 80),
          'phone': payload['phone'],
        };
      }
      await send(id, body, nonce, extra: extra);
      return {'stored': true};
    }
    if (method == 'POST' && parts.length == 3 && parts[1] == 'react') {
      return write(() async {
        final message = Uri.decodeComponent(parts.last);
        final visible = await messages(id);
        if (!visible.any((m) => m.id == message) ||
            !['❤️', '👍', '😂', '🙏', '😮', '😢'].contains(data!['emoji'])) {
          throw StateError('chat_reaction_invalid');
        }
        final key = DateTime.now().microsecondsSinceEpoch.toString();
        store.put(
          type: 'chat_reaction',
          id: key,
          scope: company,
          payload: {
            'message_id': message,
            'user': user,
            'emoji': data['emoji'],
          },
        );
        chatAudit('message.reacted', message);
        return {'saved': true};
      });
    }
    if (action == 'receipt') return {'acknowledged': false, 'local_only': true};
    if (action == 'summary') {
      final list = await messages(id);
      return {
        'summary':
            'ملخص محدود: ${list.length} رسالة مرئية في هذه المحادثة. لا يُثبت سدادًا أو حل المشكلة.',
        'suggestion': 'شكرًا لتواصلك. أراجع طلبك وأوافيك بالمعلومة المعتمدة.',
        'requires_employee_send': true,
      };
    }
    throw StateError('chat_online_capability_required');
  }

  Future<Map<String, dynamic>> localAssistantRoom() => write(() async {
    check();
    final principal = store.get('session_user', user);
    if (principal == null || !SessionUser.fromJson(principal).hasPermissionFor(company, 'screen:assistant')) {
      throw StateError('assistant_permission_denied');
    }
    final digest = sha256.convert(utf8.encode('$company\u0000$user'));
    final id = 'assistant-$digest';
    final prior = store.getScoped('message_room', company, id);
    if (prior != null) {
      room(id);
      return {'id': id};
    }
    store.database.transaction(() {
      store.put(
        type: 'message_room',
        id: id,
        scope: company,
        payload: {
          'id': id,
          'company_id': company,
          'title': 'مساعد المتجر',
          'kind': 'assistant',
          'owner': user,
          'members': {user: 'active'},
          'seq': 0,
          'joined': {user: 0},
          'created_at': DateTime.now().toUtc().toIso8601String(),
        },
      );
      room(id);
      chatAudit('assistant.archive.created', id);
    });
    return {'id': id};
  });

  @override
  Future<Stream<Map<String, dynamic>>> connectEngine(String room) async =>
      const Stream.empty();
  @override
  void typingEngine(String room, bool active) {}
  @override
  Future<void> disconnectEngine() async {}
}

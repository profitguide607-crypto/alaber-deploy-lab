import '../../../core/database/local_database.dart';
import '../../assistant/chat_engine/infrastructure/local_engine_mixin.dart';

import 'dart:convert';

import '../../../core/database/local_entity_store.dart';
import '../../../features/auth/auth_repository.dart';
import '../domain/messaging_models.dart';

/// Same-device messaging only. Never syncs or claims a remote delivery receipt.
class LocalMessaging with LocalEngineMixin implements MessagingPort {
  LocalMessaging(this.store, this.user, this.company, this.current, this.write);
  @override
  final LocalEntityStore store;
  @override
  final String user;
  @override
  final String company;
  final bool Function() current;
  @override
  final Future<T> Function<T>(Future<T> Function()) write;
  @override
  bool get local => true;
  @override
  bool get valid => current();
  @override
  void check() {
    if (!valid) throw StateError('messaging_scope_changed');
  }

  SessionUser? person(String id) {
    final row = store.get('session_user', id);
    if (row == null) return null;
    final p = SessionUser.fromJson(row);
    return p.isActive &&
            !p.isGuest &&
            !p.mustChangePassword &&
            (p.isWorkspaceOwner || p.companyRoles.containsKey(company))
        ? p
        : null;
  }

  @override
  bool get canManage =>
      valid &&
      person(user)?.hasPermissionFor(company, 'companies:manage') == true;
  @override
  Map<String, dynamic> room(String id, {bool invited = false}) {
    check();
    final row = store.getScoped('message_room', company, id);
    final viewer = person(user);
    if (row == null || row['company_id'] != company || viewer == null) {
      throw StateError('messaging_not_found');
    }
    if (!_canSeeKind(row, viewer)) {
      throw StateError('assistant_permission_denied');
    }
    final states = Map<String, dynamic>.from(row['members'] as Map);
    if (states[user] != 'active' && !(invited && states[user] == 'invited')) {
      throw StateError('messaging_not_found');
    }
    return row;
  }

  bool _canSeeKind(Map<String, dynamic> row, SessionUser viewer) =>
      row['kind'] != 'assistant' ||
      viewer.hasPermissionFor(company, 'screen:assistant');

  @override
  Future<List<ChatRoom>> rooms() async {
    check();
    final viewer = person(user);
    if (viewer == null) return [];
    return [
      for (final r in store.listScoped('message_room', company))
        if (r['company_id'] == company &&
            _canSeeKind(r, viewer) &&
            ['active', 'invited'].contains((r['members'] as Map? ?? {})[user]))
          ChatRoom.fromJson({
            ...r,
            'state': (r['members'] as Map)[user],
            ...?store.getScoped(
              'chat_preferences',
              '$company:$user',
              '${r['id']}',
            ),
            'label':
                store.getScoped(
                  'message_label',
                  '$company:$user',
                  '${r['id']}',
                )?['label'] ??
                '',
          }),
    ];
  }

  @override
  Future<List<ChatPerson>> agents() async {
    check();
    return [
      for (final r in store.listScoped('support_agent', company))
        if (r['company_id'] == company &&
            r['active'] == true &&
            person('${r['id']}') != null)
          ChatPerson(
            '${r['id']}',
            '${r['name']}',
            phone: '${r['phone'] ?? ''}',
          ),
    ];
  }

  @override
  Future<List<ChatPerson>> candidates() async {
    check();
    if (!canManage) return agents();
    return [
      for (final r in store.list('session_user'))
        if (r['id'] != user && person('${r['id']}') != null)
          ChatPerson(
            '${r['id']}',
            '${r['display_name'] ?? r['name'] ?? 'مستخدم'}',
          ),
    ];
  }

  @override
  Future<String> create(
    String title,
    String kind,
    List<String> invitees,
  ) => write(() async {
    check();
    title = chatText(title, max: 80);
    if (!['direct', 'group', 'support'].contains(kind) ||
        invitees.isEmpty ||
        invitees.length > 30 ||
        invitees.toSet().length != invitees.length ||
        invitees.contains(user)) {
      throw StateError('messaging_invalid');
    }
    final support = await agents();
    check();
    if (kind == 'group' && !canManage) throw StateError('messaging_denied');
    if (kind != 'group' && invitees.length != 1) {
      throw StateError('messaging_invalid');
    }
    if (!canManage && invitees.any((id) => !support.any((p) => p.id == id))) {
      throw StateError('messaging_denied');
    }
    if (kind == 'support' &&
        invitees.any((id) => !support.any((p) => p.id == id))) {
      throw StateError('messaging_denied');
    }
    for (final id in invitees) {
      if (person(id) == null) throw StateError('messaging_denied');
    }
    if (store
            .listScoped('message_room', company)
            .where((r) => (r['members'] as Map? ?? {})[user] == 'active')
            .length >=
        100) {
      throw StateError('messaging_limit');
    }
    final id = 'room-${DateTime.now().microsecondsSinceEpoch}';
    final states = {
      user: 'active',
      for (final id in invitees) id: kind == 'support' ? 'active' : 'invited',
    };
    final now = DateTime.now().toUtc().toIso8601String();
    store.put(
      type: 'message_room',
      id: id,
      scope: company,
      payload: {
        'id': id,
        'company_id': company,
        'title': title,
        'kind': kind,
        'owner': user,
        'members': states,
        'seq': 0,
        'joined': {
          for (final e in states.entries)
            if (e.value == 'active') e.key: 0,
        },
        'created_at': now,
      },
    );
    return id;
  });
  @override
  Future<void> accept(String id) => write(() async {
    final r = room(id, invited: true),
        members = Map<String, dynamic>.from(r['members'] as Map),
        joined = Map<String, dynamic>.from(r['joined'] as Map);
    if (members[user] == 'active') return;
    members[user] = 'active';
    joined[user] = (r['seq'] as num?)?.toInt() ?? 0;
    store.put(
      type: 'message_room',
      id: id,
      scope: company,
      payload: {...r, 'members': members, 'joined': joined},
    );
  });
  @override
  Future<void> leave(String id) => write(() async {
    final r = room(id, invited: true),
        members = Map<String, dynamic>.from(r['members'] as Map);
    members[user] = 'left';
    store.put(
      type: 'message_room',
      id: id,
      scope: company,
      payload: {...r, 'members': members},
    );
  });
  @override
  Future<List<ChatMessage>> messages(String id) async {
    final r = room(id);
    final since = ((r['joined'] as Map)[user] as num?)?.toInt() ?? 0;
    final rows =
        store
            .listScoped('message_text', company)
            .where(
              (m) =>
                  m['company_id'] == company &&
                  m['room'] == id &&
                  ((m['seq'] as num?)?.toInt() ?? 0) > since,
            )
            .toList()
          ..sort((a, b) {
            final order = (a['seq'] as num).toInt().compareTo(
              (b['seq'] as num).toInt(),
            );
            // Stable even when imported records share a sequence number.
            return order != 0 ? order : '${a['id']}'.compareTo('${b['id']}');
          });
    return rows
        .skip(rows.length > 100 ? rows.length - 100 : 0)
        .map((r) => ChatMessage.fromJson(r, local: true))
        .toList();
  }

  @override
  Future<void> send(
    String id,
    String body,
    String nonce, {
    Map<String, dynamic> extra = const {},
  }) => write(() async {
    final r = room(id);
    body = chatText(body);
    nonce = chatText(nonce, max: 80);
    final key = base64Url.encode(utf8.encode('$id\u0000$user\u0000$nonce'));
    final old = store.getScoped('message_text', company, key);
    if (old != null) {
      if (old['body'] != body ||
          (old['_request_extra'] ?? '{}') != jsonEncode(extra)) {
        throw StateError('messaging_nonce_conflict');
      }
      return;
    }
    final recent = store
        .listScoped('message_text', company)
        .where(
          (m) =>
              m['sender'] == user &&
              DateTime.tryParse('${m['created_at']}')?.isAfter(
                    DateTime.now().toUtc().subtract(const Duration(minutes: 1)),
                  ) ==
                  true,
        )
        .length;
    if (recent >= 30) throw StateError('messaging_rate_limit');
    final seq = ((r['seq'] as num?)?.toInt() ?? 0) + 1;
    store.database.transaction(() {
      store.put(
        type: 'message_text',
        id: key,
        scope: company,
        payload: {
          'id': key,
          'company_id': company,
          'room': id,
          'sender': user,
          'sender_name': person(user)?.displayName ?? 'مشارك',
          'body': body,
          ...extra,
          '_request_extra': jsonEncode(extra),
          'sender_type': canManage ? 'admin' : 'customer',
          'receiver_ids': [
            for (final id in (r['members'] as Map).keys)
              if (id != user && (r['members'] as Map)[id] == 'active') id,
          ],
          'status': 'sent',
          'is_archived': true,
          'is_deleted': false,
          'seq': seq,
          'created_at': DateTime.now().toUtc().toIso8601String(),
        },
      );
      store.put(
        type: 'message_room',
        id: id,
        scope: company,
        payload: {...r, 'seq': seq},
      );
    });
    chatAudit('message.created', key);
  });
  @override
  Future<void> label(String id, String value) => write(() async {
    room(id, invited: true);
    if (value.isNotEmpty) value = chatText(value, max: 32);
    store.put(
      type: 'message_label',
      id: id,
      scope: '$company:$user',
      payload: {'company_id': company, 'user_id': user, 'label': value},
    );
  });
  @override
  Future<void> enroll(
    String id,
    String publicName,
    String phone,
    bool active,
  ) => write(() async {
    check();
    if (!canManage || person(id) == null) throw StateError('messaging_denied');
    publicName = chatText(publicName, max: 80);
    if (phone.isNotEmpty && !RegExp(r'^\+?[0-9]{7,16}$').hasMatch(phone)) {
      throw StateError('messaging_invalid');
    }
    store.put(
      type: 'support_agent',
      id: id,
      scope: company,
      payload: {
        'id': id,
        'company_id': company,
        'name': publicName,
        'phone': phone,
        'active': active,
        'updated_by': user,
      },
    );
  });
}

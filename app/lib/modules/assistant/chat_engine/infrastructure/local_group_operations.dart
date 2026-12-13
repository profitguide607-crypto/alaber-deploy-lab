import '../../../../core/database/local_database.dart';
import '../../../../core/database/local_entity_store.dart';
import '../../../../features/auth/auth_repository.dart';

/// Group membership only. Never modifies message bodies or deletes history.
class LocalGroupOperations {
  const LocalGroupOperations(
    this.store,
    this.company,
    this.user,
    this.manager,
    this.room,
    this.audit,
  );
  final LocalEntityStore store;
  final String company, user;
  final bool manager;
  final Map<String, dynamic> Function(String id, {bool invited}) room;
  final void Function(String action, String subject) audit;

  List<Map<String, dynamic>> members(String id) {
    final r = room(id);
    if (r['kind'] != 'group') throw StateError('chat_not_group');
    final roles = Map<String, dynamic>.from(r['roles'] as Map? ?? {});
    return [
      for (final entry in (r['members'] as Map).entries)
        if (['active', 'invited'].contains(entry.value))
          {
            'id': entry.key,
            'name':
                store.get('session_user', '${entry.key}')?['display_name'] ??
                'عضو',
            'state': entry.value,
            'role': entry.key == r['owner']
                ? 'owner'
                : roles[entry.key] ?? 'member',
          },
    ];
  }

  Map<String, dynamic> update(String id, Map<String, dynamic> input) {
    final r = room(id), owner = r['owner'];
    final roles = Map<String, dynamic>.from(r['roles'] as Map? ?? {});
    final canManage = manager || owner == user;
    if (r['kind'] != 'group' || (!canManage && roles[user] != 'moderator')) {
      throw StateError('chat_group_denied');
    }
    final target = '${input['user'] ?? ''}', op = '${input['action'] ?? ''}';
    final raw = store.get('session_user', target);
    if (raw == null || target == owner) throw StateError('chat_group_target');
    final person = SessionUser.fromJson(raw);
    if (!person.isActive ||
        person.isGuest ||
        person.mustChangePassword ||
        !(person.isWorkspaceOwner ||
            person.companyRoles.containsKey(company))) {
      throw StateError('chat_group_target');
    }
    final states = Map<String, dynamic>.from(r['members'] as Map);
    final joined = Map<String, dynamic>.from(r['joined'] as Map? ?? {});
    if (op == 'invite') {
      if (states[target] == 'active') return {'saved': true};
      states[target] = 'invited';
      joined[target] = r['seq'] ?? 0;
    } else if (op == 'remove') {
      states[target] = 'left';
      roles.remove(target);
    } else if (op == 'moderator' && canManage && states[target] == 'active') {
      roles[target] = 'moderator';
    } else {
      throw StateError('chat_group_action');
    }
    store.database.transaction(() {
      store.put(
        type: 'message_room',
        id: id,
        scope: company,
        payload: {...r, 'members': states, 'joined': joined, 'roles': roles},
      );
      audit('group.$op', id);
    });
    return {'saved': true, 'no_messages_deleted': true};
  }
}

import 'dart:convert';

import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/authorization/access_registry.dart';
import 'package:app/features/auth/auth_repository.dart';

import 'native_permission_reconcile_test_support.dart';
import 'workspace_scope_test_support.dart';

const changedPolicyStaff = 'existing-local-staff';
void seedChangedPolicyStaff(
  LocalEntityStore store, {
  List<String> permissions = const ['catalog:write'],
}) {
  store.put(
    type: 'session_user',
    id: changedPolicyStaff,
    payload: {
      ...SessionUser(
        id: changedPolicyStaff,
        email: 'local-staff@example.invalid',
        displayName: 'Existing local staff',
        isLocalOnly: true,
        companyRoles: {
          localScopeCompany: CompanyRoleScope(
            roles: const ['staff'],
            permissions: permissions,
          ),
        },
      ).toJson(),
      'local_credential_id': 'existing-credential-scope',
    },
  );
}

class NativeChangedPermissionFixture {
  final base = NativePermissionReconcileFixture();
  List<String> before = ['catalog:read'];
  Future<void> initialize() async {
    await base.initialize();
    seedChangedPolicyStaff(base.original.definitions.native.scope.store);
    base.original.definitions.native.process.respond = (c, current) async =>
        respond(c);
  }

  Map<String, dynamic> respond(Map<String, dynamic> c) {
    final r = base.respond(c);
    if (c['policy'] != 'changed-source-permissions-v1') return r;
    r['changed_source_policy'] = true;
    if (c['protocol'] == 'native-permission-reconcile-preview-v1') {
      final users =
          jsonDecode((c['identity'] as Map)['manifestJson'] as String)['users']
              as List;
      var count = 0;
      r['scopes'] = (c['targets'] as List).map((t) {
        final u = users.singleWhere((u) => u['id'] == t['userId']);
        final after = u['isWorkspaceOwner'] == true
            ? List<String>.from(registeredPermissions)
            : List<String>.from(
                (u['scopes'] as List).singleWhere(
                      (s) => s['companyId'] == t['companyId'],
                    )['permissions']
                    as List,
              );
        after.sort();
        final old = List<String>.from(before)..sort();
        if (jsonEncode(old) != jsonEncode(after)) count++;
        return {
          'user_id': t['userId'],
          'company_id': t['companyId'],
          'missing': false,
          'permission_count': after.length,
          'permissions_before': old,
          'permissions_after': after,
          'added': after.where((p) => !old.contains(p)).toList(),
          'removed': old.where((p) => !after.contains(p)).toList(),
          'role_id': 'native-policy-test',
          'role_code': 'native:v2:${'a' * 64}',
        };
      }).toList();
      r['restored_scope_count'] = count;
    }
    return r;
  }

  void close() => base.close();
}

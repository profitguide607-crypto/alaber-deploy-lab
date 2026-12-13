import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../core/authorization/access_registry.dart';
import 'native_definition_manifest.dart';

class NativePermissionScopeReview {
  NativePermissionScopeReview({
    required this.userId,
    required this.companyId,
    required this.userName,
    required this.companyAr,
    required this.companyEn,
    required List<String> permissions,
    required this.active,
    required this.passwordChange,
  }) : permissions = List.unmodifiable(permissions);
  final String userId, companyId, userName, companyAr, companyEn;
  final List<String> permissions;
  final bool active, passwordChange;
}

class NativePermissionTransfer {
  NativePermissionTransfer._(
    this.command,
    this.scopeCount,
    this.permissionRows,
    this.userCount,
    List<NativePermissionScopeReview> scopes,
  ) : scopes = List.unmodifiable(scopes);
  final List<NativePermissionScopeReview> scopes;
  final Map<String, dynamic> command;
  final int scopeCount, permissionRows, userCount;
  String get requestHash => command['requestHash'] as String;
}

String _hash(Object value) =>
    sha256.convert(utf8.encode(jsonEncode(value))).toString();

/// The source workspace-owner FLAG preserves the existing owner semantics.
/// A role named 'owner'/'admin' never escalates a normal local user's set.
NativePermissionTransfer buildNativePermissions(
  Map<String, dynamic> identity,
  NativeDefinitionTransfer definitions,
) {
  final catalog = registeredPermissions.toList()..sort();
  if (catalog.toSet().length != catalog.length) {
    throw StateError('native_permission_catalog_invalid');
  }
  final companies =
      (definitions.manifest['companies'] as List)
          .map((c) => c['id'] as String)
          .toList()
        ..sort();
  final known = companies.toSet(), allowed = catalog.toSet();
  final users = List<Map<String, dynamic>>.from(
    (identity['users'] as List).map((u) => Map<String, dynamic>.from(u as Map)),
  )..sort((a, b) => (a['id'] as String).compareTo(b['id'] as String));
  final grants = <Map<String, dynamic>>[];
  for (final user in users) {
    final scopes = <String, Map<String, dynamic>>{};
    for (final raw in user['scopes'] as List) {
      final scope = Map<String, dynamic>.from(raw as Map),
          company = scope['companyId'] as String;
      if (!known.contains(company) ||
          scopes.containsKey(company) ||
          (scope['permissions'] as List).any((p) => !allowed.contains(p))) {
        throw StateError('native_permission_unresolved_scope');
      }
      scopes[company] = scope;
    }
    final owner = user['isWorkspaceOwner'] == true;
    final assigned = owner ? companies.toList() : scopes.keys.toList()
      ..sort();
    for (final company in assigned) {
      final scope = scopes[company];
      final permissions = List<String>.from(
        owner ? catalog : (scope!['permissions'] as List),
      )..sort();
      final roles = List<String>.from(scope?['roles'] as List? ?? const [])
        ..sort();
      if (roles.toSet().length != roles.length ||
          permissions.toSet().length != permissions.length) {
        throw StateError('native_permission_duplicate_scope');
      }
      grants.add({
        'userId': user['id'],
        'companyId': company,
        'permissions': permissions,
        'sourceRoles': roles,
        'workspaceOwner': owner,
        'sourceActive': user['isActive'],
        'mustChangePassword': user['mustChangePassword'],
      });
    }
  }
  final plan = {'catalog': catalog, 'companies': companies, 'grants': grants};
  final base = {
    'protocol': 'native-permission-import-v1',
    'workspaceId': definitions.workspace,
    'ownerId': definitions.owner,
    'identityRequestHash': definitions.identityHash,
    'definitionManifestHash': definitions.hash,
  };
  final requestHash = _hash({...base, 'plan': plan});
  return NativePermissionTransfer._(
    Map.unmodifiable({
      ...base,
      'catalog': List<String>.unmodifiable(catalog),
      'requestHash': requestHash,
      'operationId': 'native-permissions-$requestHash',
      'confirmed': true,
    }),
    grants.length,
    grants.fold<int>(0, (n, g) => n + (g['permissions'] as List).length),
    users.length,
    grants.map((g) {
      final user = users.singleWhere((u) => u['id'] == g['userId']);
      final company = (definitions.manifest['companies'] as List).singleWhere(
        (c) => c['id'] == g['companyId'],
      );
      return NativePermissionScopeReview(
        userId: g['userId'] as String,
        companyId: g['companyId'] as String,
        userName: (user['displayName'] ?? '').toString(),
        companyAr: company['nameAr'] as String,
        companyEn: company['nameEn'] as String,
        permissions: List<String>.from(g['permissions'] as List),
        active: g['sourceActive'] == true,
        passwordChange: g['mustChangePassword'] == true,
      );
    }).toList(),
  );
}

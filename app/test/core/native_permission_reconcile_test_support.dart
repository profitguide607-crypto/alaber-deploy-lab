import 'dart:convert';

import 'package:app/core/authorization/access_registry.dart';
import 'package:crypto/crypto.dart';
import 'package:app/features/account/native_identity_import_service.dart';

import 'native_permission_test_support.dart';

class NativePermissionReconcileFixture {
  final original = NativePermissionFixture();
  final requests = <Map<String, dynamic>>[];
  var missing = true;
  Future<void> initialize() async {
    await original.initialize();
    original.definitions.native.process.respond = (command, current) async =>
        respond(command);
  }

  Future<NativeIdentityImportReview> parent() => original.preview();
  Map<String, dynamic> respond(Map<String, dynamic> c) {
    requests.add(c);
    if (c['protocol'] == 'native-permission-reconcile-preview-v1') {
      return {
        'protocol': c['protocol'],
        'workspace_id': c['workspaceId'],
        'owner_user_id': c['ownerId'],
        'identity_request_hash': c['identityRequestHash'],
        'definition_manifest_hash': c['definitionManifestHash'],
        'source_permission_hash': c['sourcePermissionHash'],
        'challenge': c['challenge'],
        'target_hash': 'a' * 64,
        'scopes': (c['targets'] as List)
            .map(
              (t) => {
                'user_id': t['userId'],
                'company_id': t['companyId'],
                'missing': missing,
                'permission_count': registeredPermissions.length,
              },
            )
            .toList(),
        'restored_scope_count': missing ? (c['targets'] as List).length : 0,
        'authority_activated': false,
        'business_data_imported': false,
        'expires_at': DateTime.now().millisecondsSinceEpoch + 60000,
        'proof': 'b' * 64,
      };
    }
    final p = c['preview'] as Map;
    final hash = sha256.convert(utf8.encode(jsonEncode(c))).toString();
    return {
      'protocol': c['protocol'],
      'workspace_id': c['workspaceId'],
      'owner_user_id': c['ownerId'],
      'operation_id': 'native-reconcile-$hash',
      'command_hash': hash,
      'source_permission_hash': c['sourcePermissionHash'],
      'target_hash': p['target_hash'],
      'restored_scope_count': p['restored_scope_count'],
      'scopes': p['scopes'],
      'permissions_reconciled': true,
      'grants_permissions': true,
      'authority_activated': false,
      'business_data_imported': false,
    };
  }

  NativeIdentityImporter get service => original.definitions.native.service;
  void close() => original.close();
}

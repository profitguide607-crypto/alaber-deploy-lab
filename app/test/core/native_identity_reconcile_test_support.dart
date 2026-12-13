import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:app/features/account/native_identity_import_service.dart';

import 'native_identity_test_support.dart';
import 'workspace_scope_test_support.dart';

class NativeIdentityReconcileFixture {
  final native = NativeIdentityFixture();
  final requests = <Map<String, dynamic>>[];
  bool changed = true;
  Future<void> initialize() async {
    await native.initialize();
    native.process.respond = (command, current) async => respond(command);
  }

  Future<NativeIdentityImportReview> parent() =>
      native.service.preview(scopePassword);
  Map<String, dynamic> respond(Map<String, dynamic> c) {
    requests.add(c);
    if (c['protocol'] == 'native-identity-reconcile-preview-v1') {
      final source =
          jsonDecode((c['identity'] as Map)['manifestJson'] as String)['users']
              as List;
      return {
        'protocol': c['protocol'],
        'workspace_id': c['workspaceId'],
        'owner_user_id': c['ownerId'],
        'identity_request_hash': c['identityRequestHash'],
        'challenge': c['challenge'],
        'target_hash': 'a' * 64,
        'proof': 'b' * 64,
        'expires_at': DateTime.now().millisecondsSinceEpoch + 60000,
        'users': (c['targets'] as List).map((id) {
          final user = source.singleWhere((u) => u['id'] == id);
          return {
            'user_id': id,
            'fields': changed
                ? [
                    {
                      'field': 'displayName',
                      'before': 'Prior identity name',
                      'after': user['displayName'],
                    },
                  ]
                : [],
            'credential_changed': false,
            'sessions_to_revoke': 0,
          };
        }).toList(),
        'changed_user_count': changed ? (c['targets'] as List).length : 0,
        'grants_permissions': false,
        'business_data_imported': false,
        'authority_activated': false,
        'phone_ownership_verified': false,
      };
    }
    final preview = Map<String, dynamic>.from(c['preview'] as Map);
    final hash = sha256.convert(utf8.encode(jsonEncode(c))).toString();
    return {
      ...preview,
      'protocol': c['protocol'],
      'operation_id': 'native-identity-reconcile-$hash',
      'command_hash': hash,
      'identities_reconciled': true,
    };
  }

  void close() => native.close();
}

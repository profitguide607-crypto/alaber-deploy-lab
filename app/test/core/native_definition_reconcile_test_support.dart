import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:app/features/account/native_identity_import_service.dart';

import 'native_definition_test_support.dart';
import 'workspace_scope_test_support.dart';

class NativeDefinitionReconcileFixture {
  final original = NativeDefinitionFixture();
  final requests = <Map<String, dynamic>>[];
  final staged = <int>{};
  List<int> bytes = [];
  bool changed = true;
  void Function(List<dynamic>)? mutateDeltas;
  Future<void> initialize() async {
    await original.initialize();
    original.native.process.respond = (command, current) async =>
        respond(command);
  }

  Future<NativeIdentityImportReview> parent() => original.preview();
  Map<String, dynamic> respond(Map<String, dynamic> c) {
    requests.add(c);
    final common = {
      'protocol': c['protocol'],
      'workspace_id': c['workspaceId'],
      'owner_user_id': c['ownerId'],
      'transfer_id': c['transferId'],
      'manifest_hash': c['manifestHash'],
      'authority_activated': false,
    };
    if (c['protocol'] == 'native-definition-reconcile-status-v1') {
      return {
        ...common,
        'total_chunks': c['totalChunks'],
        'received_indices': staged.toList()..sort(),
      };
    }
    if (c['protocol'] == 'native-definition-reconcile-chunk-v1') {
      staged.add(c['chunkIndex'] as int);
      return {
        ...common,
        'chunk_index': c['chunkIndex'],
        'chunk_hash': c['chunkHash'],
        'staged': true,
        'canonical_committed': false,
      };
    }
    if (c['protocol'] == 'native-definition-reconcile-preview-v1') {
      final user = original.native.scope.store.get(
        'company',
        localScopeCompany,
      )!;
      final deltas = <dynamic>[
        if (changed)
          {
            'kind': 'companies',
            'id': localScopeCompany,
            'company_id': localScopeCompany,
            'name_ar': user['name_ar'],
            'name_en': user['name_en'],
            'action': 'update',
            'fields': [
              {
                'field': 'nameEn',
                'before': 'Prior approved company name',
                'after': user['name_en'],
              },
            ],
          },
      ];
      mutateDeltas?.call(deltas);
      bytes = utf8.encode(jsonEncode(deltas));
      return {
        ...common,
        'identity_request_hash': c['identityRequestHash'],
        'challenge': c['challenge'],
        'target_hash': 'b' * 64,
        'review_hash': sha256.convert(bytes).toString(),
        'review_bytes': bytes.length,
        'review_chunks': (bytes.length + 4095) ~/ 4096,
        'changed_record_count': deltas.length,
        'grants_permissions': false,
        'business_data_imported': false,
        'expires_at': DateTime.now().millisecondsSinceEpoch + 60000,
        'proof': 'a' * 64,
      };
    }
    final p = Map<String, dynamic>.from(c['preview'] as Map);
    if (c['protocol'] == 'native-definition-reconcile-review-v1') {
      final index = c['chunkIndex'] as int,
          part = bytes.sublist(
            index * 4096,
            min(bytes.length, (index + 1) * 4096),
          );
      return {
        ...common,
        'target_hash': p['target_hash'],
        'review_hash': p['review_hash'],
        'chunk_index': index,
        'total_chunks': p['review_chunks'],
        'chunk_hash': sha256.convert(part).toString(),
        'chunk_base64': base64Encode(part),
      };
    }
    final hash = sha256.convert(utf8.encode(jsonEncode(c))).toString();
    return {
      ...p,
      'protocol': c['protocol'],
      'operation_id': 'native-definition-reconcile-$hash',
      'command_hash': hash,
      'definitions_reconciled': true,
    };
  }

  void close() => original.close();
}

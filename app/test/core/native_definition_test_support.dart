import 'dart:convert';

import 'package:app/features/account/native_definition_manifest.dart';
import 'package:app/features/account/native_identity_import_service.dart';

import 'native_identity_test_support.dart';
import 'workspace_scope_test_support.dart';

class NativeDefinitionFixture {
  final native = NativeIdentityFixture();
  final Map<int, Map<String, dynamic>> staged = {};
  bool committed = false;
  static const root = '$localScopeCompany:root',
      inventory = '$localScopeCompany:inventory';
  NativeDefinitionMapping get mapping => NativeDefinitionMapping(
    companyCodes: {localScopeCompany: 'OWNER-CODE'},
    inventoryAccounts: {localScopeWarehouse: inventory},
  );
  Future<void> initialize() async {
    await native.initialize();
    final store = native.scope.store;
    store.put(
      type: 'company',
      id: localScopeCompany,
      payload: {
        ...store.get('company', localScopeCompany)!,
        'functional_currency': 'YER',
      },
    );
    store.put(
      type: 'warehouse',
      id: localScopeWarehouse,
      payload: {
        ...store.get('warehouse', localScopeWarehouse)!,
        'code': 'MAIN',
        'is_default': true,
        'storefront_enabled': true,
      },
    );
    for (final posting in [false, true]) {
      final id = posting ? inventory : root;
      store.put(
        type: 'ledger_account',
        id: id,
        payload: {
          'id': id,
          '_company': localScopeCompany,
          'code': posting ? '1310' : '1000',
          'name_ar': posting ? 'حساب مخزون' : 'الأصول',
          'name_en': posting ? 'Inventory' : 'Assets',
          'account_type': 'asset',
          'normal_balance': 'debit',
          'parent_account_id': posting ? root : null,
          'is_posting': posting ? 1 : 0,
          'is_active': 1,
          'currencies': 'YER,USD',
          'fx_rate': 1,
          'role': posting ? 'inventory_main' : 'assets',
          'currency_mode': 'multi',
        },
      );
    }
    native.process.respond = (payload, current) async => respond(payload);
  }

  Future<NativeIdentityImportReview> preview({
    NativeDefinitionMapping? override,
  }) => native.service.preview(
    scopePassword,
    definitionMapping: override ?? mapping,
  );
  Map<String, dynamic> respond(Map<String, dynamic> payload) {
    final base = {
      'workspace_id': payload['workspaceId'],
      'owner_user_id': payload['ownerId'],
      'transfer_id': payload['transferId'],
      'manifest_hash': payload['manifestHash'],
      'authority_activated': false,
    };
    switch (payload['protocol']) {
      case 'native-definition-status-v1':
        return {
          ...base,
          'protocol': payload['protocol'],
          'total_chunks': payload['totalChunks'],
          'received_indices': staged.keys.toList()..sort(),
          'definitions_imported': committed,
        };
      case 'native-definition-chunk-v1':
        staged.putIfAbsent(
          payload['chunkIndex'] as int,
          () => Map.from(payload),
        );
        return {
          ...base,
          'protocol': payload['protocol'],
          'chunk_index': payload['chunkIndex'],
          'chunk_hash': payload['chunkHash'],
          'staged': true,
          'canonical_committed': false,
        };
      case 'native-definition-commit-v1':
        final bytes = <int>[];
        for (var i = 0; i < staged.length; i++) {
          bytes.addAll(base64Decode(staged[i]!['chunkBase64'] as String));
        }
        final value = jsonDecode(utf8.decode(bytes)) as Map;
        committed = true;
        return {
          ...base,
          'protocol': payload['protocol'],
          'identity_request_hash': payload['identityRequestHash'],
          'imported_companies': (value['companies'] as List).length,
          'imported_accounts': (value['accounts'] as List).length,
          'imported_warehouses': (value['warehouses'] as List).length,
          if (value['protocol'] == 'native-definition-manifest-v2')
            'imported_cost_centers': (value['costCenters'] as List).length,
          'imported_currency_support': (value['accounts'] as List).fold<int>(
            0,
            (sum, a) => sum + (a['currencies'] as List).length,
          ),
          'definitions_imported': true,
          'grants_permissions': false,
          'business_data_imported': false,
        };
      default:
        return native.process.receipt(payload);
    }
  }

  void close() => native.close();
}

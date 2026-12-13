import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../../core/database/local_entity_store.dart';

part 'native_cost_center_definitions.dart';

class NativeDefinitionMapping {
  NativeDefinitionMapping({
    Map<String, String> companyCodes = const {},
    Map<String, String> inventoryAccounts = const {},
  }) : companyCodes = Map.unmodifiable(companyCodes),
       inventoryAccounts = Map.unmodifiable(inventoryAccounts);
  final Map<String, String> companyCodes, inventoryAccounts;
}

class NativeDefinitionTransfer {
  NativeDefinitionTransfer._(
    this.manifest,
    this.bytes,
    this.hash,
    this.identityHash,
    this.workspace,
    this.owner,
    this.companies,
    this.accounts,
    this.warehouses,
    this.currencySupport,
    this.costCenters,
  );
  final Map<String, dynamic> manifest;
  final List<int> bytes;
  final String hash, identityHash, workspace, owner;
  final int companies, accounts, warehouses, currencySupport, costCenters;
  String get transferId => 'native-definitions-$hash';
  int get chunkCount => (bytes.length + 65535) ~/ 65536;
  Map<String, dynamic> _base(String protocol) => {
    'protocol': protocol,
    'workspaceId': workspace,
    'ownerId': owner,
    'identityRequestHash': identityHash,
    'transferId': transferId,
    'manifestHash': hash,
    'totalChunks': chunkCount,
    'confirmed': true,
  };
  Map<String, dynamic> chunk(int index) {
    if (index < 0 || index >= chunkCount) throw RangeError.index(index, bytes);
    final part = bytes.sublist(
      index * 65536,
      min(bytes.length, (index + 1) * 65536),
    );
    return {
      ..._base('native-definition-chunk-v1'),
      'chunkIndex': index,
      'chunkHash': sha256.convert(part).toString(),
      'chunkBase64': base64Encode(part),
    };
  }

  Map<String, dynamic> get commit => _base('native-definition-commit-v1');
}

String nativeDefinitionSnapshot(LocalEntityStore store) => jsonEncode([
  store.database.entityRecords('company'),
  store.database.entityRecords('ledger_account'),
  store.database.entityRecords('warehouse'),
  store.database.entityRecords('cost_center'),
]);
bool _flag(Object? value, {bool defaultValue = false}) {
  if (value == null) return defaultValue;
  if (value == true || value == 1) return true;
  if (value == false || value == 0) return false;
  throw StateError('native_definition_flag_requires_review');
}

String _text(Map<String, dynamic> row, String key) {
  final value = row[key];
  if (value is! String || value.trim() != value || value.isEmpty) {
    throw StateError('native_definition_field_requires_review');
  }
  return value;
}

List<String> _currencies(Map<String, dynamic> row) {
  final raw =
      row['currencies'] ?? row['supported_currencies'] ?? row['currency'];
  if (raw == null) return [];
  final values = raw is String
      ? raw.split(',')
      : raw is List
      ? List<String>.from(raw)
      : throw StateError('native_definition_currency_requires_review');
  final result =
      values.map((v) => v.trim()).where((v) => v.isNotEmpty).toSet().toList()
        ..sort();
  if (result.any((v) => !RegExp(r'^[A-Z]{3}$').hasMatch(v))) {
    throw StateError('native_definition_currency_requires_review');
  }
  return result;
}

/// Only canonical definitions are projected; every original source field is
/// retained in the immutable manifest as well. No balances or business writes.
NativeDefinitionTransfer buildNativeDefinitions(
  LocalEntityStore store,
  NativeDefinitionMapping mapping, {
  required String workspace,
  required String owner,
  required String identityHash,
}) {
  final local =
      store
          .list('company')
          .where((c) => c['local_only'] == true || c['local_only'] == 1)
          .toList()
        ..sort((a, b) => '${a['id']}'.compareTo('${b['id']}'));
  if (local.isEmpty) {
    throw StateError('native_definition_local_company_required');
  }
  final companyIds = local.map((c) => _text(c, 'id')).toSet();
  if (mapping.companyCodes.keys.any((k) => !companyIds.contains(k))) {
    throw StateError('native_definition_mapping_scope_changed');
  }
  final companies = [
    for (final c in local)
      {
        'id': _text(c, 'id'),
        'code':
            mapping.companyCodes[c['id']] ??
            c['code'] ??
            (throw StateError('native_definition_company_code_required')),
        'nameAr': _text(c, 'name_ar'),
        'nameEn': _text(c, 'name_en'),
        'functionalCurrency': c['functional_currency'] ?? c['currency'],
        'active': _flag(c['is_active'], defaultValue: true),
        'source': c,
      },
  ];
  final rows =
      store
          .list('ledger_account')
          .where((a) => companyIds.contains(a['_company']))
          .toList()
        ..sort((a, b) => '${a['id']}'.compareTo('${b['id']}'));
  final accounts = <Map<String, dynamic>>[];
  for (final a in rows) {
    final currencies = _currencies(a);
    final mode =
        a['currency_mode'] ?? (currencies.length > 1 ? 'multi' : 'single');
    accounts.add({
      'id': _text(a, 'id'),
      'companyId': _text(a, '_company'),
      'code': _text(a, 'code'),
      'nameAr': _text(a, 'name_ar'),
      'nameEn': _text(a, 'name_en'),
      'type': _text(a, 'account_type'),
      'normalBalance': _text(a, 'normal_balance'),
      'parentId': a['parent_account_id'],
      'systemKey': a['system_key'],
      'posting': _flag(a['is_posting']),
      'active': _flag(a['is_active'], defaultValue: true),
      'currencyMode': mode,
      'currencies': currencies,
      'source': a,
    });
  }
  final warehouses = <Map<String, dynamic>>[];
  final sourceWarehouses =
      store
          .list('warehouse')
          .where((w) => companyIds.contains(w['company_id']))
          .toList()
        ..sort((a, b) => '${a['id']}'.compareTo('${b['id']}'));
  if (mapping.inventoryAccounts.keys.any(
    (id) => !sourceWarehouses.any((w) => w['id'] == id),
  )) {
    throw StateError('native_definition_mapping_scope_changed');
  }
  for (final w in sourceWarehouses) {
    final inventory =
        mapping.inventoryAccounts[w['id']] ?? w['inventory_account_id'];
    final match = accounts.where(
      (a) =>
          a['id'] == inventory &&
          a['companyId'] == w['company_id'] &&
          a['posting'] == true &&
          a['type'] == 'asset',
    );
    if (inventory is! String ||
        match.length != 1 ||
        (w['inventory_account_id'] != null &&
            inventory != w['inventory_account_id'])) {
      throw StateError('native_definition_inventory_mapping_required');
    }
    warehouses.add({
      'id': _text(w, 'id'),
      'companyId': _text(w, 'company_id'),
      'code': _text(w, 'code'),
      'nameAr': _text(w, 'name_ar'),
      'nameEn': _text(w, 'name_en'),
      'inventoryAccountId': inventory,
      'isDefault': _flag(w['is_default']),
      'storefrontEnabled': _flag(w['storefront_enabled'], defaultValue: true),
      'active': _flag(w['is_active'], defaultValue: true),
      'costCenterId': w['cost_center_id'],
      'source': w,
    });
  }
  final centers = nativeCostCenterDefinitions(store, companyIds);
  _nativeCostCenterWarehouseLinks(centers, warehouses);
  final manifest = <String, dynamic>{
    'protocol': centers.isEmpty
        ? 'native-definition-manifest-v1'
        : 'native-definition-manifest-v2',
    'workspaceId': workspace,
    'ownerId': owner,
    'identityRequestHash': identityHash,
    'companies': companies,
    'accounts': accounts,
    'warehouses': warehouses,
    if (centers.isNotEmpty) 'costCenters': centers,
  };
  final bytes = utf8.encode(jsonEncode(manifest));
  if (bytes.length > 64 * 1024 * 1024) {
    throw StateError('native_definition_transfer_requires_smaller_batch');
  }
  return NativeDefinitionTransfer._(
    Map.unmodifiable(manifest),
    List.unmodifiable(bytes),
    sha256.convert(bytes).toString(),
    identityHash,
    workspace,
    owner,
    companies.length,
    accounts.length,
    warehouses.length,
    accounts.fold<int>(0, (sum, a) => sum + (a['currencies'] as List).length),
    centers.length,
  );
}

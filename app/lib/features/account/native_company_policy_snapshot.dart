import 'dart:convert';

import '../../core/database/local_entity_store.dart';

const nativePolicyFiscalFields = [
  'fiscal_starts_on',
  'fiscal_ends_on',
  'accounting_basis',
  'inventory_method',
];
const nativePolicyMappingFields = [
  'inventory_variance_account_id',
  'rounding_account_id',
  'stock_adjustment_account_id',
  'cost_mapping_revision',
  'cost_mappings_approved_by',
  'cost_mappings_reason',
  'cost_mappings_approved_at',
  'defaults_origin',
];

class NativePolicySnapshot {
  NativePolicySnapshot._(
    this.company,
    this.sourceJson,
    this.historyJson,
    this.hasHistory,
  );
  final String company, sourceJson, historyJson;
  final bool hasHistory;
  Map<String, dynamic> get source =>
      Map<String, dynamic>.from(jsonDecode(sourceJson) as Map);
  String get fingerprint => jsonEncode([company, sourceJson, historyJson]);
}

NativePolicySnapshot nativePolicySnapshot(
  LocalEntityStore store,
  String company,
) {
  final row = store.get('company_accounting_policy', company);
  if (row == null ||
      row['company_id'] != company ||
      store.database.hasOutstandingSyncOperation(
        'company_accounting_policy',
        company,
      )) {
    throw StateError('native_company_policy_requires_source_review');
  }
  final fields = {
    'id',
    '_company',
    '_scope',
    'company_id',
    'local_only',
    'revision',
    ...nativePolicyFiscalFields,
    ...nativePolicyMappingFields,
  };
  if (row.keys.any((key) => !fields.contains(key))) {
    throw StateError('native_company_policy_unknown_source_field');
  }
  final history = <Map<String, dynamic>>[];
  for (final type in [
    'catalog_journal_entry',
    'fiscal_period',
    'local_fiscal_period',
  ]) {
    for (final record in store.list(type)) {
      if ((record['_company'] ?? record['company_id']) != company) continue;
      if (type != 'catalog_journal_entry' && record['status'] != 'closed') {
        continue;
      }
      // Only a local invalidation fingerprint; never transfer business/history
      // rows, amounts or dates as invented imported history.
      history.add({
        'type': type,
        'id': record['id'],
        'status': record['status'],
        'revision': record['revision'],
        'from': record['starts_on'],
        'to': record['ends_on'],
      });
    }
  }
  history.sort((a, b) => jsonEncode(a).compareTo(jsonEncode(b)));
  return NativePolicySnapshot._(
    company,
    jsonEncode(row),
    jsonEncode(history),
    history.isNotEmpty,
  );
}

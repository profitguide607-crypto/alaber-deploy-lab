import '../../core/database/local_entity_store.dart';

/// Administrative mappings to dedicated EXISTING analytic expense accounts.
/// No chart account is created, renamed, inferred, or repurposed automatically.
class LocalCostPolicy {
  LocalCostPolicy(this.store, this.company);
  final LocalEntityStore store;
  final String company;
  static const purposes = <String, String>{
    'inventory_variance_account_id': 'inventory_variance',
    'rounding_account_id': 'rounding',
    'stock_adjustment_account_id': 'stock_adjustment',
  };
  Map<String, dynamic> get policy =>
      store.get('company_accounting_policy', company) ?? {};

  static bool eligible(
    Map<String, dynamic> row,
    String purpose,
    String currency,
  ) {
    final role = '${row['role'] ?? ''}';
    return row['account_type'] == 'expense' &&
        row['normal_balance'] == 'debit' &&
        (row['is_active'] == true || row['is_active'] == 1) &&
        (row['is_posting'] == true || row['is_posting'] == 1) &&
        (role.isEmpty || role == purpose) &&
        '${row['currencies'] ?? row['supported_currencies'] ?? row['currency'] ?? ''}'
            .split(RegExp(r'[^A-Z]+'))
            .contains(currency);
  }

  Map<String, dynamic> account(String id, String purpose, String currency) {
    final row = store.get('ledger_account', id);
    if (row == null ||
        (row['_company'] ?? row['company_id']) != company ||
        !eligible(row, purpose, currency) ||
        store
                .list('ledger_account')
                .where(
                  (r) =>
                      (r['_company'] ?? r['company_id']) == company &&
                      r['code'] == row['code'],
                )
                .length !=
            1) {
      throw StateError('dedicated_cost_account_requires_configuration');
    }
    return row;
  }

  Map<String, dynamic> mapping(String key, String currency) {
    final p = policy, purpose = purposes[key];
    final id = p[key], revision = p['cost_mapping_revision'];
    if (purpose == null ||
        id is! String ||
        id.isEmpty ||
        revision is! int ||
        revision <= 0 ||
        '${p['cost_mappings_approved_by'] ?? ''}'.isEmpty ||
        '${p['cost_mappings_reason'] ?? ''}'.trim().length < 10) {
      throw StateError('dedicated_cost_account_requires_configuration');
    }
    final row = account(id, purpose, currency);
    return {
      'account_id': id,
      'account_code': row['code'],
      'purpose': purpose,
      'revision': revision,
      'approved_by': p['cost_mappings_approved_by'],
      'reason': p['cost_mappings_reason'],
      'currency': currency,
    };
  }

  Map<String, dynamic> changes(
    Map<String, dynamic> body,
    String actor,
    String currency,
  ) {
    final old = policy;
    final requested = <String, String?>{};
    var changed = false;
    for (final key in purposes.keys) {
      final input = body.containsKey(key) ? body[key] : old[key];
      if (input != null && (input is! String || input.trim().isEmpty)) {
        throw StateError('dedicated_cost_account_requires_configuration');
      }
      final id = input as String?;
      if (id != null) account(id, purposes[key]!, currency);
      requested[key] = id;
      changed = changed || id != old[key];
    }
    final ids = requested.values.whereType<String>().toList();
    if (ids.toSet().length != ids.length) {
      throw StateError('cost_accounts_must_be_distinct');
    }
    if (!changed) return requested;
    final reason = '${body['costMappingsReason'] ?? ''}'.trim();
    if (reason.length < 10 || reason.length > 1000 || actor.isEmpty) {
      throw StateError('cost_mapping_approval_reason_required');
    }
    return {
      ...requested,
      'cost_mapping_revision': (old['cost_mapping_revision'] as int? ?? 0) + 1,
      'cost_mappings_approved_by': actor,
      'cost_mappings_reason': reason,
      'cost_mappings_approved_at': DateTime.now().toUtc().toIso8601String(),
    };
  }
}

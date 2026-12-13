import '../../features/accounting/default_chart_of_accounts.dart';
import '../database/local_entity_store.dart';
import 'neutral_company_currency.dart';

/// Only called while creating a NEW explicitly local company. Never repairs
/// existing balances, changes a user's mappings, or seeds commerce records.
void seedNeutralCompanyDefaults(
  LocalEntityStore store,
  String company,
  String currency, {
  DateTime? today,
}) {
  final owner = store.get('company', company);
  if (owner?['local_only'] != true ||
      !RegExp(r'^[A-Z]{3}$').hasMatch(currency)) {
    throw StateError('neutral_defaults_require_local_company');
  }
  registerNewCompanyCurrency(store, currency);
  seedDefaultChart(store, companyId: company, functionalCurrency: currency);
  final year = (today ?? DateTime.now()).year;
  final purposes = {
    'inventory_variance_account_id': [
      '5351',
      'فروق تكلفة المخزون',
      'inventory_variance',
    ],
    'rounding_account_id': ['5352', 'فروق التقريب', 'rounding'],
    'stock_adjustment_account_id': ['5353', 'تسويات الجرد', 'stock_adjustment'],
  };
  if (store.get('company_accounting_policy', company) == null) {
    final mappings = <String, String>{};
    for (final entry in purposes.entries) {
      final code = entry.value[0], id = '$company:$code';
      if (store
          .list('ledger_account')
          .any((r) => r['_company'] == company && r['code'] == code)) {
        throw StateError('neutral_default_account_collision');
      }
      store.put(
        type: 'ledger_account',
        id: id,
        payload: {
          'id': id,
          'code': code,
          'name_ar': entry.value[1],
          'name_en': entry.value[2],
          'account_type': 'expense',
          'normal_balance': 'debit',
          'is_active': 1,
          'is_posting': 1,
          'parent_account_id': '$company:5300',
          '_company': company,
          'currency': currency,
          'currencies': currency,
          'role': entry.value[2],
          'source': 'neutral_company_defaults_v1',
        },
      );
      mappings[entry.key] = id;
    }
    store.put(
      type: 'company_accounting_policy',
      id: company,
      payload: {
        'company_id': company,
        'local_only': true,
        'revision': 1,
        'accounting_basis': 'accrual',
        'inventory_method': 'weighted_average',
        'fiscal_starts_on': '$year-01-01',
        'fiscal_ends_on': '$year-12-31',
        ...mappings,
        'cost_mapping_revision': 1,
        'cost_mappings_approved_by': 'system:neutral_defaults_v1',
        'cost_mappings_reason':
            'تهيئة افتراضية لشركة جديدة قابلة لتعديل المالك',
        'cost_mappings_approved_at': DateTime.now().toUtc().toIso8601String(),
        'defaults_origin': 'neutral_company_defaults_v1',
      },
    );
  }
  if (!store.list('warehouse').any((r) => r['company_id'] == company)) {
    final id = '$company:main';
    store.put(
      type: 'warehouse',
      id: id,
      payload: {
        'id': id,
        'company_id': company,
        '_scope': company,
        'code': 'MAIN',
        'name_ar': 'المستودع الرئيسي',
        'name_en': 'Main warehouse',
        'local_only': true,
        'is_active': true,
        'storefront_enabled': true,
        'is_default': true,
      },
    );
  }
}

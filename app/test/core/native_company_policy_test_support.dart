import 'package:app/features/account/native_company_policy_snapshot.dart';

import 'native_account_key_live_support.dart';
import 'workspace_scope_test_support.dart';

const policyAccountFields = [
  'inventory_variance_account_id',
  'rounding_account_id',
  'stock_adjustment_account_id',
];
const policyRoles = ['inventory_variance', 'rounding', 'stock_adjustment'];
NativeAccountKeyLiveFixture policyLiveFixture() => NativeAccountKeyLiveFixture(
  fullApp: true,
  configure: (x) {
    final store = x.native.scope.store;
    for (var i = 0; i < 3; i++) {
      final id = '$localScopeCompany:cost-$i';
      store.put(
        type: 'ledger_account',
        id: id,
        payload: {
          'id': id,
          '_company': localScopeCompany,
          'code': '${5351 + i}',
          'name_ar': 'حساب تكلفة محايد $i',
          'name_en': 'Dedicated neutral cost $i',
          'account_type': 'expense',
          'normal_balance': 'debit',
          'parent_account_id': null,
          'is_posting': 1,
          'is_active': 1,
          'currencies': 'YER,USD',
          'currency_mode': 'multi',
          'role': policyRoles[i],
        },
      );
    }
    store.put(
      type: 'company_accounting_policy',
      id: localScopeCompany,
      payload: {
        'id': localScopeCompany,
        '_company': localScopeCompany,
        'company_id': localScopeCompany,
        'local_only': true,
        'revision': 7,
        'fiscal_starts_on': '2026-01-01',
        'fiscal_ends_on': '2026-12-31',
        'accounting_basis': 'accrual',
        'inventory_method': 'weighted_average',
        for (var i = 0; i < 3; i++)
          policyAccountFields[i]: '$localScopeCompany:cost-$i',
        'cost_mapping_revision': 3,
        'cost_mappings_approved_by': localScopeOwner,
        'cost_mappings_reason': 'Original explicit source mapping approval',
        'cost_mappings_approved_at': '2026-01-01T00:00:00.000Z',
      },
    );
  },
);
String policyFingerprint(NativeAccountKeyLiveFixture h) =>
    nativePolicySnapshot(h.x.native.scope.store, localScopeCompany).fingerprint;
Map<String, dynamic> policyRow(NativeAccountKeyLiveFixture h) =>
    h.x.native.scope.store.get('company_accounting_policy', localScopeCompany)!;
void editPolicy(NativeAccountKeyLiveFixture h, Map<String, dynamic> updates) =>
    h.x.native.scope.store.put(
      type: 'company_accounting_policy',
      id: localScopeCompany,
      payload: {...policyRow(h), ...updates},
    );

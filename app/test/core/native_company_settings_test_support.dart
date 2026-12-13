import 'native_account_key_live_support.dart';
import 'workspace_scope_test_support.dart';

const originalTaxAccount = '$localScopeCompany:tax-output';
NativeAccountKeyLiveFixture companySettingsFixture({bool tax = true}) =>
    NativeAccountKeyLiveFixture(
      fullApp: true,
      configure: (x) {
        final store = x.native.scope.store;
        final company = store.get('company', localScopeCompany)!;
        store.put(
          type: 'company',
          id: localScopeCompany,
          payload: {
            ...company,
            'address_line': 'Original source address',
            'city': 'Sanaa',
            'country_code': 'ye',
          },
        );
        store.put(
          type: 'ledger_account',
          id: originalTaxAccount,
          payload: {
            'id': originalTaxAccount,
            '_company': localScopeCompany,
            'code': '2400',
            'name_ar': 'ضريبة مخرجات محايدة',
            'name_en': 'Neutral original output tax',
            'account_type': 'liability',
            'normal_balance': 'credit',
            'parent_account_id': null,
            'is_posting': 1,
            'is_active': 1,
            'currencies': 'YER,USD',
            'currency_mode': 'multi',
            'role': 'tax_sales',
          },
        );
        if (!tax) return;
        final head = <String, dynamic>{
          'id': localScopeCompany,
          '_company': localScopeCompany,
          'revision': 2,
          'enabled': true,
          'display_mode': 'summary',
          'price_mode': 'exclusive',
          'rounding_mode': 'half_up',
          'rounding_scope': 'line',
          'taxTypes': ['vat'],
          'taxTreatments': ['standard'],
          'jurisdiction_code': 'YE',
          'document_scope': {
            'sales': true,
            'purchases': false,
            'payments': false,
            'income': false,
          },
          'effective_from': '2024-01-01',
          'updated_by': localScopeOwner,
          'immutable': true,
        };
        final version = {...head, 'id': '$localScopeCompany:2'},
            id = '$localScopeCompany:STD:2024-01-01';
        final draft = <String, dynamic>{
          'id': id,
          '_company': localScopeCompany,
          'code': 'STD',
          'name_ar': 'ضريبة محايدة',
          'name_en': 'Original neutral VAT',
          'tax_type': 'vat',
          'treatment': 'standard',
          'scope': 'sales',
          'base': 'net',
          'rate_bps': 500,
          'ratePercent': 5.0,
          'effective_from': '2024-01-01',
          'effective_to': null,
          'output_account_id': originalTaxAccount,
          'source_reference': 'Original legal reference',
          'approval_status': 'draft',
          'created_by': localScopeOwner,
        };
        final rule = {
          ...draft,
          'approval_status': 'approved',
          'approved_by': localScopeOwner,
          'approval_reason': 'Original explicit legal approval',
          'immutable': true,
        };
        store.put(
          type: 'local_sales_tax_settings',
          id: localScopeCompany,
          payload: head,
        );
        store.put(
          type: 'local_sales_tax_version',
          id: version['id'] as String,
          payload: version,
        );
        store.put(type: 'local_sales_tax_rule', id: id, payload: rule);
        void audit(
          String action,
          String resource,
          Map<String, dynamic> data,
          String at,
        ) {
          store.put(
            type: 'audit_event',
            id: '$action:$resource',
            payload: {
              '_company': localScopeCompany,
              'actor_id': localScopeOwner,
              'action': action,
              'resource_id': resource,
              'data': data,
              'at': at,
            },
          );
        }

        audit(
          'tax.sales.settings',
          version['id'] as String,
          head,
          '2023-12-01T00:00:00.000Z',
        );
        audit('tax.sales.draft', id, draft, '2023-12-01T00:00:00.000Z');
        audit('tax.sales.approved', id, {
          'reason': rule['approval_reason'],
          'before': draft,
        }, '2023-12-02T00:00:00.000Z');
      },
    );

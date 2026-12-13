import 'package:flutter/material.dart';

import '../../core/database/local_entity_store.dart';
import 'native_definition_manifest.dart';

/// Explicit owner choices only. A missing warehouse-account link is never
/// guessed from names, sort order, the first account, or a default price/amount.
class NativeDefinitionMappingFields extends StatelessWidget {
  const NativeDefinitionMappingFields({
    super.key,
    required this.store,
    required this.companyCodes,
    required this.inventoryAccounts,
    required this.enabled,
    required this.onCompany,
    required this.onInventory,
  });
  final LocalEntityStore store;
  final Map<String, String> companyCodes, inventoryAccounts;
  final bool enabled;
  final void Function(String, String) onCompany, onInventory;
  @override
  Widget build(BuildContext context) {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    String t(String a, String e) => ar ? a : e;
    final companies = store
        .list('company')
        .where((c) => c['local_only'] == true || c['local_only'] == 1)
        .toList();
    final ids = companies.map((c) => c['id']).toSet();
    final warehouses = store
        .list('warehouse')
        .where((w) => ids.contains(w['company_id']));
    final accounts = store.list('ledger_account');
    List<Map<String, dynamic>> centers = const [];
    var centerReviewRequired = false;
    try {
      centers = nativeCostCenterDefinitions(store, ids.cast<String>());
    } catch (_) {
      centerReviewRequired = true;
    }
    String centerName(Map<String, dynamic> c) =>
        (ar ? c['nameAr'] : c['nameEn']).toString();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (centerReviewRequired)
          Text(
            t(
              'تحتاج تعريفات مراكز التكلفة إلى مراجعة قبل النقل.',
              'Cost-center definitions require review before transfer.',
            ),
          ),
        if (centers.isNotEmpty)
          ExpansionTile(
            key: const Key('native-definition-cost-centers'),
            title: Text(
              t(
                'مراكز التكلفة: ${centers.length}',
                'Cost centers: ${centers.length}',
              ),
            ),
            children: [
              SizedBox(
                height: 180,
                child: ListView.builder(
                  itemCount: centers.length,
                  itemBuilder: (context, index) {
                    final c = centers[index];
                    final parent = centers
                        .where((p) => p['id'] == c['parentId'])
                        .firstOrNull;
                    final links = warehouses
                        .where((w) => w['cost_center_id'] == c['id'])
                        .map(
                          (w) => (ar ? w['name_ar'] : w['name_en']).toString(),
                        )
                        .join(ar ? '، ' : ', ');
                    return ListTile(
                      title: Text(centerName(c)),
                      subtitle: Text(
                        [
                          c['active'] == true
                              ? t('نشط', 'Active')
                              : t('غير نشط', 'Inactive'),
                          if (parent != null)
                            t(
                              'يتبع: ${centerName(parent)}',
                              'Parent: ${centerName(parent)}',
                            ),
                          if (links.isNotEmpty)
                            t('المستودعات: $links', 'Warehouses: $links'),
                        ].join(' · '),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        Text(
          t(
            'الرموز لا تغيّر المعرّفات الأصلية. عيّن حساب المخزون لكل مستودع غير مربوط؛ لا ينشئ هذا النقل أرصدة أو قيوداً.',
            'Codes do not change original IDs. Choose an inventory account for each unbound warehouse. No balances or journals are created.',
          ),
        ),
        for (final company in companies)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: TextFormField(
              key: Key('native-definition-code-${company['id']}'),
              enabled: enabled,
              initialValue:
                  companyCodes[company['id']] ??
                  company['code']?.toString() ??
                  '',
              maxLength: 160,
              decoration: InputDecoration(
                counterText: '',
                labelText: t(
                  'رمز المشغّل: ${company['name_ar'] ?? company['id']}',
                  'Runtime code: ${company['name_en'] ?? company['id']}',
                ),
              ),
              onChanged: (value) => onCompany('${company['id']}', value.trim()),
            ),
          ),
        for (final warehouse in warehouses)
          if (warehouse['inventory_account_id'] == null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: DropdownButtonFormField<String>(
                key: Key('native-definition-inventory-${warehouse['id']}'),
                isExpanded: true,
                initialValue: inventoryAccounts[warehouse['id']],
                decoration: InputDecoration(
                  labelText: t(
                    'حساب مخزون: ${warehouse['name_ar'] ?? warehouse['id']}',
                    'Inventory account: ${warehouse['name_en'] ?? warehouse['id']}',
                  ),
                ),
                items: [
                  for (final account in accounts)
                    if (account['_company'] == warehouse['company_id'] &&
                        (account['is_posting'] == true ||
                            account['is_posting'] == 1) &&
                        account['account_type'] == 'asset' &&
                        account['is_active'] != false &&
                        account['is_active'] != 0)
                      DropdownMenuItem(
                        value: '${account['id']}',
                        child: Text(
                          '${account['code']} — ${ar ? account['name_ar'] : account['name_en']}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                ],
                onChanged: enabled
                    ? (value) {
                        if (value != null) {
                          onInventory('${warehouse['id']}', value);
                        }
                      }
                    : null,
              ),
            ),
      ],
    );
  }
}

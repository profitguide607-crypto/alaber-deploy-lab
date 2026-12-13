import 'package:flutter/material.dart';

import 'native_identity_import_service.dart';

/// Exact, digest-verified metadata review inside the existing owner dialog.
/// Record references are rendered as names, not private storage/role IDs.
class NativeDefinitionReconcileDetails extends StatelessWidget {
  const NativeDefinitionReconcileDetails({
    super.key,
    required this.parent,
    this.preview,
  });
  final NativeIdentityImportReview parent;
  final NativeDefinitionReconcileReview? preview;
  @override
  Widget build(BuildContext context) {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    String t(String a, String b) => ar ? a : b;
    final m = parent.definitions!.manifest;
    final deltas = preview?.deltas ?? <Map<String, dynamic>>[];
    final rows = [
      for (final kind in ['companies', 'accounts', 'costCenters', 'warehouses'])
        ...(m[kind] ?? []) as List,
    ];
    final labels = {
      'companies': t('شركة', 'Company'),
      'accounts': t('حساب دليل', 'Chart account'),
      'costCenters': t('مركز تكلفة', 'Cost center'),
      'warehouses': t('مستودع', 'Warehouse'),
      'code': t('الرمز', 'Code'),
      'nameAr': t('الاسم العربي', 'Arabic name'),
      'nameEn': t('الاسم الإنجليزي', 'English name'),
      'type': t('النوع', 'Type'),
      'normalBalance': t('طبيعة الرصيد', 'Normal balance'),
      'parentId': t('التعريف الأب', 'Parent definition'),
      'systemKey': t('المفتاح النظامي', 'System key'),
      'posting': t('حساب ترحيل', 'Posting account'),
      'active': t('نشط', 'Active'),
      'currencyMode': t('نمط العملات', 'Currency mode'),
      'currencies': t('عملات الحساب', 'Account currencies'),
      'inventoryAccountId': t('حساب المخزون', 'Inventory account'),
      'costCenterId': t('مركز التكلفة', 'Cost center'),
      'isDefault': t('افتراضي', 'Default'),
      'storefrontEnabled': t('ظهور المتجر', 'Storefront enabled'),
      'createdBy': t('منشئ المركز', 'Center creator'),
    };
    String value(String field, dynamic raw) {
      if (raw == null) return t('غير محدد', 'Not set');
      if (raw is bool) return raw ? t('نعم', 'Yes') : t('لا', 'No');
      if (raw is List) return raw.join('، ');
      if (['parentId', 'inventoryAccountId', 'costCenterId'].contains(field)) {
        final found = rows.where((r) => r['id'] == raw);
        return found.length == 1
            ? found.single[ar ? 'nameAr' : 'nameEn'] as String
            : t('مرجع سابق محفوظ', 'Preserved previous reference');
      }
      if (field == 'createdBy') {
        final users = parent.identityUsers.where((u) => u.id == raw);
        return users.length == 1
            ? users.single.name
            : t('مستخدم سابق', 'Existing user');
      }
      return raw.toString();
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          t(
            'تُجهز دفعات تعريفات مشفرة دون تطبيقها، ثم معاينة كاملة للبصمة والفروق. الموافقة المستقلة التالية تطبق الفروق كلها ذرياً. يُسمح بالأسماء وإضافة الحسابات والمستودعات والمراكز وعملات الحسابات المتعددة وربط مركز كان فارغاً. لا حذف أو أرصدة أو قيود أو تغيير لبنية حساب قائم أو عملة الشركة أو منح صلاحيات أو رفع للحجر.',
            'Encrypted definition chunks are staged without applying them, followed by a complete digest-verified change review. Separate approval applies every displayed difference atomically. Names, new accounts/warehouses/centers, additional multi-account currencies and previously empty center links are supported. No deletion, balances, journals, existing accounting structure or company-currency changes, grants or quarantine release.',
          ),
        ),
        if (preview != null)
          Text(
            '${t('سجلات ستتغير', 'Records to change')}: ${preview!.changedRecords}',
          ),
        if (preview != null)
          SizedBox(
            width: 360,
            height: 250,
            child: ListView.builder(
              itemCount: deltas.length,
              itemBuilder: (context, index) {
                final row = deltas[index];
                return ExpansionTile(
                  key: ValueKey('native-definition-delta-$index'),
                  title: Text(
                    '${row['action'] == 'insert' ? t('إضافة', 'Add') : t('تحديث', 'Update')} — ${row[ar ? 'name_ar' : 'name_en']}',
                  ),
                  subtitle: Text(labels[row['kind']]!),
                  children: [
                    for (final delta in row['fields'] as List)
                      ListTile(
                        dense: true,
                        title: Text(
                          labels[delta['field']] ?? t('تعريف', 'Definition'),
                        ),
                        subtitle: Text(
                          '${value(delta['field'] as String, delta['before'])} → ${value(delta['field'] as String, delta['after'])}',
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
      ],
    );
  }
}

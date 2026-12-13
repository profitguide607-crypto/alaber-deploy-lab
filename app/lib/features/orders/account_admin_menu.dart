import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/authorization/permission_policy.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../navigation/navigation_catalog.dart';

List<Widget> accountAdminMenu(BuildContext context, WidgetRef ref) {
  final user = ref.watch(sessionProvider).asData?.value;
  final company = PermissionPolicy.resolveCompanyId(user,
    selectedCompanyId: ref.watch(selectedCompanyProvider));
  final arabic = Localizations.localeOf(context).languageCode == 'ar';
  final visible = administrationDestinations.where((item) =>
    PermissionPolicy.screen(user, item.path, companyId: company)).toList();
  const groups = {
    'catalog': ['الكتالوج والمنتجات', 'Catalog and products'],
    'sales': ['المبيعات والموافقات', 'Sales and approvals'],
    'supply': ['التوريد والمخزون', 'Supply and inventory'],
    'finance': ['المالية والمدفوعات', 'Finance and payments'],
    'channels': ['التوزيع والشركاء', 'Distribution and partners'],
    'settings': ['الإدارة والإعدادات', 'Administration and settings'],
  };
  return [
    for (final group in groups.entries)
      if (visible.any((item) => item.group == group.key))
        Card(child: ExpansionTile(
          key: PageStorageKey('admin-menu-${group.key}'),
          initiallyExpanded: group.key == 'sales',
          title: Text(group.value[arabic ? 0 : 1], style: const TextStyle(fontWeight: FontWeight.w700)),
          children: [for (final item in visible.where((item) => item.group == group.key))
            ListTile(leading: Icon(item.icon), title: Text(arabic ? item.ar : item.en),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(item.path)),
          ],
        )),
  ];
}

import '../company/company_categories_screen.dart';
import '../../core/authorization/permission_policy.dart';
import '../../core/widgets/header_tools.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/localization/app_strings.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../../core/widgets/metadata_context.dart';
import 'catalog_repository.dart';
import 'catalog_admin_repository.dart';
import 'catalog_category_dialog.dart';

/// Uses the same category IDs/slugs as the product editor and store filter.
/// No independent taxonomy, starter data, fabricated attributes or new roles.
class CatalogCategoriesScreen extends ConsumerStatefulWidget {
  const CatalogCategoriesScreen({super.key});
  @override
  ConsumerState<CatalogCategoriesScreen> createState() => _CategoriesState();
}

class _CategoriesState extends ConsumerState<CatalogCategoriesScreen> {
  String _query = '';
  bool _busy = false;
  Future<void> _create(String company) async {
    if (_busy) return;
    final actor = ref.read(sessionProvider).asData?.value;
    if (actor == null || !actor.hasPermissionFor(company, 'catalog:write')) {
      return;
    }
    final pin = pinMetadataContext(ref, company);
    final repository = ref.read(catalogAdminRepositoryProvider);
    bool current() =>
        mounted &&
        pin() &&
        identical(repository, ref.read(catalogAdminRepositoryProvider));
    if (!current()) return;
    setState(() => _busy = true);
    try {
      final saved = await showCatalogCategoryDialog(
        context,
        isCurrent: current,
        onSave: (body) async {
          if (!current()) {
            throw StateError('catalogue_category_context_changed');
          }
          await repository.createCategory(company, body);
          if (!current()) {
            throw StateError('catalogue_category_context_changed');
          }
        },
      );
      if (saved == true && current()) ref.invalidate(categoriesProvider);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ar = context.strings.isArabic;
    final company = ref.watch(selectedCompanyProvider);
    final actor = ref.watch(sessionProvider).asData?.value;
    final mayWrite =
        company != null &&
        actor != null &&
        actor.isActive &&
        !actor.isGuest &&
        !actor.mustChangePassword &&
        actor.hasPermissionFor(company, 'catalog:write');
    final categories = ref.watch(categoriesProvider);
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          actions: const [HeaderTools()],
          title: Text(ar ? 'تصنيفات المنتجات' : 'Product categories'),
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Text(
                    ar
                        ? 'التصنيفات نفسها المستخدمة عند إضافة المنتجات وفي المتجر.'
                        : 'The same categories used by the product editor and store.',
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    enabled: !_busy,
                    decoration: InputDecoration(
                      hintText: ar
                          ? 'ابحث عن تصنيف المنتج'
                          : 'Search product categories',
                      prefixIcon: const Icon(Icons.search),
                    ),
                    onChanged: (value) => setState(() => _query = value),
                  ),
                  if (mayWrite)
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TextButton.icon(
                        onPressed: _busy ? null : () => _create(company),
                        icon: const Icon(Icons.add),
                        label: Text(context.strings.createCategory),
                      ),
                    ),
                  if (mayWrite)
                    TextButton.icon(
                      onPressed: _busy
                          ? null
                          : () async {
                              await Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      const CompanyCategoriesScreen(),
                                ),
                              );
                              if (mounted) ref.invalidate(categoriesProvider);
                            },
                      icon: const Icon(Icons.edit_note),
                      label: Text(
                        ar
                            ? 'إدارة الأسماء والتصنيفات'
                            : 'Manage category names',
                      ),
                    ),
                  if (PermissionPolicy.screen(
                    actor,
                    '/admin/storefront',
                    companyId: company,
                  ))
                    TextButton.icon(
                      onPressed: _busy
                          ? null
                          : () => context.push('/admin/storefront'),
                      icon: const Icon(Icons.dashboard_customize_outlined),
                      label: Text(
                        ar
                            ? 'هوية المتجر وبطاقات العرض'
                            : 'Store identity and display cards',
                      ),
                    ),
                  if (mayWrite)
                    TextButton.icon(
                      onPressed: _busy
                          ? null
                          : () => context.push('/admin/catalog'),
                      icon: const Icon(Icons.inventory_2_outlined),
                      label: Text(
                        ar
                            ? 'إدارة أسماء المنتجات وخصائصها'
                            : 'Manage product names and properties',
                      ),
                    ),
                  if (_busy) const LinearProgressIndicator(),
                ],
              ),
            ),
            Expanded(
              child: categories.when(
                skipLoadingOnReload: false,
                skipLoadingOnRefresh: false,
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) => Center(
                  child: TextButton.icon(
                    onPressed: () => ref.invalidate(categoriesProvider),
                    icon: const Icon(Icons.refresh),
                    label: Text(context.strings.retry),
                  ),
                ),
                data: (items) => CategoryCatalogList(
                  items: items,
                  query: _query,
                  enabled: !_busy,
                  onSelected: (category) => context.go(
                    Uri(
                      path: '/catalog',
                      queryParameters: {'category': category.slug},
                    ).toString(),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CategoryCatalogList extends StatelessWidget {
  const CategoryCatalogList({
    super.key,
    required this.items,
    required this.query,
    required this.onSelected,
    this.enabled = true,
  });
  final List<CatalogCategory> items;
  final String query;
  final ValueChanged<CatalogCategory> onSelected;
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    final ar = context.strings.isArabic;
    final q = query.trim().toLowerCase();
    final filtered = items
        .where(
          (c) =>
              c.id.isNotEmpty &&
              c.slug.isNotEmpty &&
              '${c.nameAr} ${c.nameEn} ${c.slug}'.toLowerCase().contains(q),
        )
        .toList();
    if (filtered.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            ar ? 'لا توجد تصنيفات مطابقة. تُضاف التصنيفات من إدارة الكتالوج.' : 'No matching categories. Add categories from catalog management.',
          ),
        ),
      );
    }
    return ListView.builder(
      itemCount: filtered.length,
      itemBuilder: (context, index) {
        final category = filtered[index];
        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
              child: Text(
                category.nameFor(ar).trim().isEmpty
                    ? '•'
                    : String.fromCharCode(
                        category.nameFor(ar).trim().runes.first,
                      ),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            title: Text(
              category.nameFor(ar).trim().isNotEmpty
                  ? category.nameFor(ar)
                  : category.slug,
            ),
            subtitle: Text(
              ar
                  ? 'عرض منتجات هذا التصنيف'
                  : 'Browse products in this category',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: enabled ? () => onSelected(category) : null,
          ),
        );
      },
    );
  }
}

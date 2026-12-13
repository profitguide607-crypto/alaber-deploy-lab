import '../../core/widgets/header_tools.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/localization/app_strings.dart';
import '../../core/routing/unsaved_changes_guard.dart';
import '../auth/auth_repository.dart';
import 'catalog_admin_actions.dart';
import 'catalog_admin_forms.dart';
import 'catalog_admin_lists.dart';
import 'catalog_admin_products.dart';
import 'catalog_admin_strings.dart';
import 'catalog_admin_repository.dart';
import 'catalog_import_export.dart';
import 'catalog_product_variants.dart';
import 'catalog_repository.dart';

class CatalogAdminScreenView extends StatelessWidget {
  const CatalogAdminScreenView({
    required this.user,
    required this.companies,
    required this.categories,
    required this.companyId,
    required this.companyCurrency,
    required this.minorUnit,
    required this.draft,
    required this.busy,
    this.commandNotice,
    required this.searchQuery,
    required this.listRefresh,
    required this.form,
    required this.slug,
    required this.nameAr,
    required this.nameEn,
    required this.description,
    required this.sku,
    required this.productSearch,
    required this.variants,
    required this.categoryId,
    required this.guard,
    required this.repository,
    required this.onCompanyChanged,
    required this.onRetryCompanies,
    required this.onSearchChanged,
    required this.onImportExportChanged,
    required this.onImportBusyChanged,
    required this.onSelectProduct,
    required this.onCreateCategory,
    required this.onResetEditor,
    required this.onCategoryChanged,
    required this.onRetryCategories,
    required this.onAddVariant,
    required this.onRemoveVariant,
    required this.onSubmit,
    required this.onSetPrice,
    required this.onPublish,
    super.key,
  });

  final SessionUser user;
  final AsyncValue<List<StoreCompany>> companies;
  final AsyncValue<List<CatalogCategory>> categories;
  final String? companyId;
  final String companyCurrency;
  final int minorUnit;
  final Map<String, dynamic>? draft;
  final bool busy;
  final String? commandNotice;
  final String searchQuery;
  final int listRefresh;
  final GlobalKey<FormState> form;
  final TextEditingController slug;
  final TextEditingController nameAr;
  final TextEditingController nameEn;
  final TextEditingController description;
  final TextEditingController sku;
  final TextEditingController productSearch;
  final List<CatalogVariantDraft> variants;
  final String? categoryId;
  final UnsavedChangesController guard;
  final CatalogAdminRepository repository;
  final ValueChanged<String?> onCompanyChanged;
  final VoidCallback onRetryCompanies;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onImportExportChanged;
  final ValueChanged<bool> onImportBusyChanged;
  final ValueChanged<Map<String, dynamic>> onSelectProduct;
  final VoidCallback? onCreateCategory;
  final VoidCallback? onResetEditor;
  final ValueChanged<String?> onCategoryChanged;
  final VoidCallback onRetryCategories;
  final VoidCallback onAddVariant;
  final ValueChanged<int> onRemoveVariant;
  final VoidCallback? onSubmit;
  final VoidCallback? onSetPrice;
  final VoidCallback? onPublish;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final writableCompanies =
        companies.asData?.value
            .where((item) => user.hasPermissionFor(item.id, 'catalog:write'))
            .toList() ??
        const <StoreCompany>[];
    final selectedWritable =
        writableCompanies.any((item) => item.id == companyId)
        ? companyId
        : null;
    return UnsavedChangesScope(
      controller: guard,
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.adminCatalog),
          actions: [
            const HeaderTools(),
            IconButton(
              onPressed: () =>
                  UnsavedChangesHost.of(context)
                      .runIfSafe(context, () => context.go('/account')),
              icon: const Icon(Icons.person_outline),
            ),
          ],
        ),
        body: AbsorbPointer(
          absorbing: busy,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              companies.when(
                loading: () => const LinearProgressIndicator(),
                error: (error, _) =>
                    _Retry(message: s.networkError, onRetry: onRetryCompanies),
                data: (items) => DropdownButtonFormField<String>(
                  key: ValueKey(companyId),
                  initialValue: selectedWritable,
                  decoration: InputDecoration(labelText: s.selectCompany),
                  items: writableCompanies
                      .map(
                        (item) => DropdownMenuItem(
                          value: item.id,
                          child: Text(
                            '${item.nameFor(s.isArabic)} · ${item.currency}',
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: busy || writableCompanies.isEmpty
                      ? null
                      : onCompanyChanged,
                ),
              ),
              const SizedBox(height: 18),
              if (companyId != null) ...[
                TextField(
                  controller: productSearch,
                  decoration: InputDecoration(
                    labelText: context.strings.searchProducts,
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: IconButton(
                      tooltip: context.strings.retry,
                      onPressed: () => onSearchChanged(productSearch.text),
                      icon: const Icon(Icons.search),
                    ),
                  ),
                  textInputAction: TextInputAction.search,
                  onSubmitted: onSearchChanged,
                ),
                const SizedBox(height: 8),
                CatalogImportExportPanel(
                  key: ValueKey('catalog-import:$companyId'),
                  enabled: !busy,
                  companyId: companyId!,
                  repository: repository,
                  onChanged: onImportExportChanged,
                  onBusyChanged: onImportBusyChanged,
                ),
                const SizedBox(height: 8),
                CatalogAdminProductList(
                  key: ValueKey('$companyId:$searchQuery:$listRefresh'),
                  companyId: companyId!,
                  query: searchQuery,
                  repository: repository,
                  onEdit: (row) {
                    if (!busy) onSelectProduct(row);
                  },
                ),
              ],
              if (companyId != null)
                ServerCatalogLists(
                  companyId: companyId!,
                  repository: repository,
                ),
              const SizedBox(height: 12),
              Card(
                child: ListTile(
                  title: Text(s.createCategory),
                  trailing: const Icon(Icons.add),
                  onTap: onCreateCategory,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      draft == null
                          ? s.createProduct
                          : context.strings.editProductDetails,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  if (draft != null)
                    TextButton.icon(
                      onPressed: onResetEditor,
                      icon: const Icon(Icons.add),
                      label: Text(s.createProduct),
                    ),
                ],
              ),
              if (commandNotice != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    commandNotice!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              AbsorbPointer(
                absorbing: busy,
                child: CatalogProductForm(
                  formKey: form,
                  categories: categories,
                  selectedCategoryId: categoryId,
                  onCategoryChanged: onCategoryChanged,
                  onRetryCategories: onRetryCategories,
                  slug: slug,
                  nameAr: nameAr,
                  nameEn: nameEn,
                  description: description,
                  sku: sku,
                  variants: variants,
                  minorUnit: minorUnit,
                  onAddVariant: onAddVariant,
                  onRemoveVariant: onRemoveVariant,
                  currency: companyCurrency,
                  busy: busy,
                  editing: draft != null,
                  submitLabel: draft == null
                      ? s.createProduct
                      : context.strings.saveChanges,
                  onSubmit: busy ? null : onSubmit,
                ),
              ),
              if (draft != null)
                AbsorbPointer(
                  absorbing: busy,
                  child: CatalogAdminActions(
                    product: draft!,
                    busy: busy,
                    companyId: companyId,
                    onSetPrice: onSetPrice,
                    onPublish: onPublish,
                    repository: repository,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Retry extends StatelessWidget {
  const _Retry({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(message)),
      TextButton(onPressed: onRetry, child: Text(context.strings.retry)),
    ],
  );
}

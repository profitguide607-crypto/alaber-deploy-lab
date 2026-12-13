import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/localization/app_strings.dart';
import '../../core/widgets/company_scope_picker.dart';
import 'catalog_repository.dart';
import 'store_components.dart';
import 'store_product_density.dart';

export 'store_product_density.dart';

class StoreScopeControls extends StatelessWidget {
  const StoreScopeControls({
    super.key,
    required this.companies,
    required this.selectedCompany,
    required this.warehouses,
    required this.selectedWarehouse,
    required this.onCompanyChanged,
    required this.onWarehouseChanged,
    required this.retryCompanies,
    required this.retryWarehouses,
    required this.onManageWarehouses,
  });

  final AsyncValue<List<StoreCompany>> companies;
  final String? selectedCompany;
  final AsyncValue<List<StoreWarehouse>> warehouses;
  final String? selectedWarehouse;
  final ValueChanged<String?> onCompanyChanged;
  final ValueChanged<String?> onWarehouseChanged;
  final VoidCallback retryCompanies;
  final VoidCallback retryWarehouses;
  final VoidCallback onManageWarehouses;

  @override
  Widget build(BuildContext context) {
    final companyControl = companies.when(
      loading: () => const LinearProgressIndicator(),
      error: (error, _) => StoreInlineError(
        message: context.strings.networkError,
        retry: retryCompanies,
      ),
      data: (items) => CompanyScopePicker(
        selected: selectedCompany,
        companies: items,
        onChanged: onCompanyChanged,
      ),
    );
    final warehouseControl = selectedCompany == null
        ? const SizedBox.shrink()
        : warehouses.when(
            loading: () => const LinearProgressIndicator(),
            error: (error, _) => StoreInlineError(
              message: context.strings.networkError,
              retry: retryWarehouses,
            ),
            data: (items) => items.isEmpty
                ? Card(
                    child: ListTile(
                      leading: const Icon(Icons.warehouse_outlined),
                      title: Text(context.strings.noWarehouses),
                      trailing: TextButton(
                        onPressed: onManageWarehouses,
                        child: Text(context.strings.manageWarehouses),
                      ),
                    ),
                  )
                : DropdownButtonFormField<String>(
                    key: ValueKey('$selectedCompany:$selectedWarehouse'),
                    initialValue: items.any((item) => item.id == selectedWarehouse)
                        ? selectedWarehouse
                        : null,
                    decoration: InputDecoration(
                      labelText: context.strings.store,
                      prefixIcon: const Icon(Icons.warehouse_outlined),
                    ),
                    items: items
                        .map(
                          (warehouse) => DropdownMenuItem(
                            value: warehouse.id,
                            child: Text(
                              warehouse.nameFor(context.strings.isArabic),
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: onWarehouseChanged,
                  ),
          );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (selectedCompany != null && constraints.maxWidth >= 620) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: companyControl),
              const SizedBox(width: 12),
              Expanded(child: warehouseControl),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            companyControl,
            if (selectedCompany != null) ...[
              const SizedBox(height: 10),
              warehouseControl,
            ],
          ],
        );
      },
    );
  }
}

class StoreBrowseHeading extends StatelessWidget {
  const StoreBrowseHeading({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.strings, theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.isArabic ? 'المتجر' : 'Store',
            style: theme.textTheme.labelLarge?.copyWith(
              letterSpacing: 3,
              color: theme.colorScheme.onPrimaryContainer,
            ),
          ),
          const SizedBox(height: 12),
          Semantics(
            header: true,
            child: Text(
              s.welcome,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.onPrimaryContainer,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            s.subtitle,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onPrimaryContainer,
            ),
          ),
        ],
      ),
    );
  }
}

class StoreEmptyResults extends StatelessWidget {
  const StoreEmptyResults({
    super.key,
    required this.filtered,
    required this.onReset,
  });
  final bool filtered;
  final VoidCallback onReset;
  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 16),
      child: Column(
        children: [
          Icon(
            filtered ? Icons.search_off : Icons.inventory_2_outlined,
            size: 56,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 16),
          Text(s.noProducts, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            s.isArabic
                ? (filtered
                      ? 'جرّب كلمات أقل أو أزل بعض عوامل التصفية.'
                      : 'ستظهر المنتجات المنشورة هنا عند توفرها.')
                : (filtered
                      ? 'Try fewer keywords or remove some filters.'
                      : 'Published products will appear here when available.'),
            textAlign: TextAlign.center,
          ),
          if (filtered)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: OutlinedButton.icon(
                onPressed: onReset,
                icon: const Icon(Icons.restart_alt),
                label: Text(s.clearFilters),
              ),
            ),
        ],
      ),
    );
  }
}

class StoreLoadingGrid extends StatelessWidget {
  const StoreLoadingGrid({super.key});
  @override
  Widget build(BuildContext context) => Semantics(
    label: context.strings.isArabic ? 'تحميل المنتجات' : 'Loading products',
    child: LayoutBuilder(
      builder: (context, constraints) {
        final count = StoreGridLayout.columns(constraints.maxWidth);
        return Column(
          children: [
            const LinearProgressIndicator(),
            const SizedBox(height: 16),
            Row(
              children: [
                for (var i = 0; i < count; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(7),
                      child: Container(
                        height: 220,
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    ),
  );
}

class StorePageControls extends StatelessWidget {
  const StorePageControls({
    super.key,
    required this.offset,
    required this.count,
    required this.onPrevious,
    required this.onNext,
  });
  final int offset, count;
  final VoidCallback onPrevious, onNext;
  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          TextButton.icon(
            onPressed: offset == 0 ? null : onPrevious,
            icon: const Icon(Icons.chevron_left),
            label: Text(s.previous),
          ),
          Text(
            '${(offset ~/ 30) + 1}',
            semanticsLabel: s.isArabic
                ? 'الصفحة ${(offset ~/ 30) + 1}'
                : 'Page ${(offset ~/ 30) + 1}',
          ),
          TextButton.icon(
            onPressed: count < 30 ? null : onNext,
            icon: const Icon(Icons.chevron_right),
            label: Text(s.next),
          ),
        ],
      ),
    );
  }
}

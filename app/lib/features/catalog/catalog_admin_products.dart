import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';
import 'catalog_admin_strings.dart';
import 'catalog_admin_repository.dart';

class CatalogAdminProductList extends StatefulWidget {
  const CatalogAdminProductList({
    required this.companyId,
    required this.query,
    required this.repository,
    required this.onEdit,
    super.key,
  });

  final String companyId;
  final String query;
  final CatalogAdminRepository repository;
  final ValueChanged<Map<String, dynamic>> onEdit;

  @override
  State<CatalogAdminProductList> createState() => _CatalogAdminProductListState();
}

class _CatalogAdminProductListState extends State<CatalogAdminProductList> {
  late Future<List<dynamic>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void didUpdateWidget(covariant CatalogAdminProductList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.companyId != widget.companyId || oldWidget.query != widget.query) {
      _future = _load();
    }
  }

  Future<List<dynamic>> _load() =>
      widget.repository.products(widget.companyId, query: widget.query);

  void _retry() => setState(() => _future = _load());

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: FutureBuilder<List<dynamic>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LinearProgressIndicator();
          }
          if (snapshot.hasError) {
            return Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(child: Text(context.strings.networkError)),
                  TextButton(
                    onPressed: _retry,
                    child: Text(context.strings.retry),
                  ),
                ],
              ),
            );
          }
          final items = snapshot.data ?? const [];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.strings.productList,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(context.strings.noProducts),
                )
              else
                ...items.map((value) {
                  final item = (value as Map).cast<String, dynamic>();
                  final status = item['status']?.toString() ?? '';
                  final variant = item['variant_name']?.toString();
                  final subtitle =
                      [
                            item['sku']?.toString(),
                            (context.strings.isArabic
                                    ? item['category_name_ar']
                                    : item['category_name_en'] ??
                                          item['category_name_ar'])
                                ?.toString(),
                            if (variant != null && variant.isNotEmpty) variant,
                            context.strings.productStatus(status),
                            if (item['local_pending'] == true)
                              context.strings.syncPending,
                          ]
                          .whereType<String>()
                          .where((part) => part.isNotEmpty)
                          .join(' · ');
                  return ListTile(
                    key: ValueKey('${item['id']}:${item['variant_id']}'),
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      status == 'active'
                          ? Icons.inventory_2_outlined
                          : Icons.edit_note_outlined,
                    ),
                    title: Text(
                      (context.strings.isArabic
                              ? item['name_ar']
                              : item['name_en'] ?? item['name_ar'])
                          ?.toString() ??
                          item['slug']?.toString() ??
                          '',
                    ),
                    subtitle: Text(subtitle),
                    isThreeLine: item['local_pending'] == true,
                    trailing: IconButton(
                      tooltip: context.strings.editProductDetails,
                      onPressed: () => widget.onEdit(item),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                    onTap: () => widget.onEdit(item),
                  );
                }),
            ],
          );
        },
      ),
    ),
  );
}

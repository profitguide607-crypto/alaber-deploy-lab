import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';
import 'catalog_admin_repository.dart';

class ServerCatalogLists extends StatefulWidget {
  const ServerCatalogLists({
    required this.companyId,
    required this.repository,
    super.key,
  });
  final String companyId;
  final CatalogAdminRepository repository;

  @override
  State<ServerCatalogLists> createState() => _ServerCatalogListsState();
}

class _ServerCatalogListsState extends State<ServerCatalogLists> {
  late Future<List<dynamic>> _drafts;
  late Future<List<dynamic>> _recipes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ServerCatalogLists oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.companyId != widget.companyId ||
        oldWidget.repository != widget.repository) {
      _load();
    }
  }

  void _load() {
    _drafts = widget.repository.drafts(widget.companyId);
    _recipes = widget.repository.recipes(widget.companyId);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      CatalogListCard(
        title: context.strings.catalogDrafts,
        empty: context.strings.noDrafts,
        future: _drafts,
        item: (item) {
          final missing = (item['missing_recipe_count'] as num?)?.toInt() ?? 0;
          return ListTile(
            leading: const Icon(Icons.edit_note_outlined),
            title: Text('${item['name_ar'] ?? item['slug']} · ${item['sku']}'),
            subtitle: Text(
              '${item['category_name_ar'] ?? ''} · ${item['variant_count'] ?? 0} variants'
              '${missing > 0 ? ' · ${context.strings.missingRecipe}' : ''}',
            ),
          );
        },
      ),
      CatalogListCard(
        title: context.strings.bundleRecipes,
        empty: context.strings.noRecipes,
        future: _recipes,
        item: (item) {
          final components = (item['components'] as List?)?.length ?? 0;
          return ListTile(
            leading: const Icon(Icons.account_tree_outlined),
            title: Text('${item['product_name_ar']} · ${item['variant_name']}'),
            subtitle: Text('${item['variant_sku']} · $components components'),
          );
        },
      ),
    ],
  );
}

class CatalogListCard extends StatelessWidget {
  const CatalogListCard({
    required this.title,
    required this.empty,
    required this.future,
    required this.item,
    super.key,
  });
  final String title;
  final String empty;
  final Future<List<dynamic>> future;
  final Widget Function(dynamic) item;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: FutureBuilder<List<dynamic>>(
        future: future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LinearProgressIndicator();
          }
          if (snapshot.hasError) return Text(context.strings.networkError);
          final values = snapshot.data ?? const [];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              if (values.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(empty),
                )
              else
                ...values.map(item),
            ],
          );
        },
      ),
    ),
  );
}

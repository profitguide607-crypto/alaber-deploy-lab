import '../../../core/widgets/header_tools.dart';

import 'package:flutter/material.dart';

import 'catalog_models.dart';

/// Amazon-style browse-by-type screen: searchable type list, root categories
/// and a drill-down into the type's filterable attributes.
class ProductTypeBrowser extends StatefulWidget {
  const ProductTypeBrowser({
    super.key,
    required this.types,
    this.onTypeSelected,
  });

  final List<ProductTypeDef> types;
  final void Function(ProductTypeDef type)? onTypeSelected;

  @override
  State<ProductTypeBrowser> createState() => _ProductTypeBrowserState();
}

class _ProductTypeBrowserState extends State<ProductTypeBrowser> {
  String _query = '';
  String? _expandedId;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final List<ProductTypeDef> roots = ProductTypeDef.roots(widget.types)
        .where((ProductTypeDef t) => t.matches(_query))
        .toList(growable: false);

    return Scaffold(
      appBar: AppBar(
        actions: const [HeaderTools()],
        title: const Text('أنواع المنتجات'),
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'ابحث عن نوع المنتج',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                isDense: true,
              ),
              onChanged: (String value) => setState(() => _query = value),
            ),
          ),
          Expanded(
            child: roots.isEmpty
                ? Center(
                    child: Text(
                      'لا توجد أنواع مطابقة',
                      style: theme.textTheme.bodyMedium,
                    ),
                  )
                : ListView.builder(
                    itemCount: roots.length,
                    itemBuilder: (BuildContext context, int index) {
                      final ProductTypeDef type = roots[index];
                      final List<ProductTypeDef> children =
                          ProductTypeDef.childrenOf(widget.types, type.id);
                      final bool open = _expandedId == type.id;
                      return Card(
                        margin: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        child: ExpansionTile(
                          key: ValueKey<String>(type.id),
                          initiallyExpanded: open,
                          onExpansionChanged: (bool value) => setState(
                            () => _expandedId = value ? type.id : null,
                          ),
                          leading: CircleAvatar(
                            backgroundColor: theme.colorScheme.primaryContainer,
                            child: Text(
                              type.name.substring(0, 1),
                              style: TextStyle(
                                color: theme.colorScheme.onPrimaryContainer,
                              ),
                            ),
                          ),
                          title: Text(type.name),
                          subtitle: Text(
                            '${type.attributes.length} خاصية • ${children.length} نوع فرعي',
                            style: theme.textTheme.bodySmall,
                          ),
                          children: <Widget>[
                            if (children.isNotEmpty)
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                children: children
                                    .map(
                                      (ProductTypeDef child) => ActionChip(
                                        label: Text(child.name),
                                        onPressed: () =>
                                            widget.onTypeSelected?.call(child),
                                      ),
                                    )
                                    .toList(growable: false),
                              ),
                            if (type.filterableAttributes.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  8,
                                  16,
                                  0,
                                ),
                                child: Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Text(
                                    'خصائص الفلترة',
                                    style: theme.textTheme.labelLarge,
                                  ),
                                ),
                              ),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: type.filterableAttributes
                                  .map(
                                    (AttributeDef a) => Chip(
                                      label: Text(
                                        '${a.label}${a.required ? ' *' : ''}',
                                      ),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                  )
                                  .toList(growable: false),
                            ),
                            const SizedBox(height: 8),
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: TextButton.icon(
                                onPressed: () =>
                                    widget.onTypeSelected?.call(type),
                                icon: const Icon(Icons.arrow_forward),
                                label: const Text('عرض منتجات هذا النوع'),
                              ),
                            ),
                            const SizedBox(height: 4),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

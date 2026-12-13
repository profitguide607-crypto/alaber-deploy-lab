import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';
import 'catalog_admin_repository.dart';
import 'catalog_image_panel.dart';
import 'catalog_admin_strings.dart';

class CatalogAdminActions extends StatelessWidget {
  const CatalogAdminActions({
    required this.product,
    required this.busy,
    required this.companyId,
    required this.onSetPrice,
    required this.onPublish,
    required this.repository,
    super.key,
  });

  final Map<String, dynamic> product;
  final bool busy;
  final String? companyId;
  final VoidCallback? onSetPrice;
  final VoidCallback? onPublish;
  final CatalogAdminRepository repository;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(top: 20),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.strings.productStatus(product['status']?.toString() ?? ''),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          SelectableText(
            'Product ID: ${product['id']}\nVariant ID: ${product['variantId'] ?? '—'}',
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: busy ? null : onSetPrice,
            icon: const Icon(Icons.price_change_outlined),
            label: Text(context.strings.unitPrice),
          ),
          if (onPublish != null) ...[
            const SizedBox(height: 6),
            FilledButton.tonalIcon(
              onPressed: busy ? null : onPublish,
              icon: const Icon(Icons.publish_outlined),
              label: Text(context.strings.publish),
            ),
            const SizedBox(height: 8),
            Text(
              context.strings.publishRequirements,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (companyId != null && product['id'] != null)
            CatalogImagePanel(
              companyId: companyId!,
              productId: product['id'].toString(),
              repository: repository,
            ),
        ],
      ),
    ),
  );
}

import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';
import 'catalog_repository.dart';
import 'inventory_movement_models.dart';

class InventoryReceiptLines extends StatelessWidget {
  const InventoryReceiptLines({
    super.key,
    required this.lines,
    required this.error,
    required this.currency,
    required this.onRemove,
  });
  final List<StockMovementLineDraft> lines;
  final String error;
  final CurrencyUnit? currency;
  final ValueChanged<StockMovementLineDraft> onRemove;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (error.isNotEmpty)
        Text(
          error,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      if (lines.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            context.strings.receiptLines,
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
      for (final line in lines)
        Card(
          child: ListTile(
            dense: true,
            title: Text(line.variantLabel),
            subtitle: Text(
              '${context.strings.quantity}: ${line.quantity} · ${context.strings.stockUnitCost}: ${currency?.format(line.unitCostMinor) ?? line.unitCostMinor}',
            ),
            trailing: IconButton(
              tooltip: context.strings.remove,
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: () => onRemove(line),
            ),
          ),
        ),
    ],
  );
}

import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';
import 'product_purchase_selection.dart';

class ProductPurchaseControls extends StatelessWidget {
  const ProductPurchaseControls({
    super.key,
    required this.selection,
    required this.quantity,
    required this.busy,
    required this.scopeReady,
    required this.onQuantity,
    required this.onAdd,
  });
  final ProductPurchaseSelection selection;
  final int quantity;
  final bool busy, scopeReady;
  final ValueChanged<int> onQuantity;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final s = context.strings, theme = Theme.of(context);
    final ar = s.isArabic;
    final reason = switch (selection.blockedReason) {
      'cached_description' => s.cachedDescriptionOnly,
      'inactive' =>
        ar
            ? 'هذا المنتج غير متاح للشراء حالياً.'
            : 'This product is not available for purchase.',
      'price_unavailable' =>
        ar ? 'السعر أو دقة العملة غير متاحين؛ لا يمكن تأكيد الشراء.' : 'Price or currency precision is unavailable; purchase is disabled.',
      'stock_unknown' => s.stockUnknown,
      'out_of_stock' => s.outOfStock,
      _ => s.inStock,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            selection.formattedPrice,
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(
              selection.canAdd(quantity)
                  ? Icons.check_circle_outline
                  : Icons.info_outline,
              color: theme.colorScheme.primary,
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(reason)),
          ],
        ),
        if (!scopeReady)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              ar
                  ? 'اختر الشركة والمستودع من المتجر للمتابعة.'
                  : 'Select a company and warehouse in the store to continue.',
            ),
          ),
        const SizedBox(height: 20),
        Text(ar ? 'الكمية' : 'Quantity', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: theme.colorScheme.outlineVariant),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: ar ? 'تقليل الكمية' : 'Decrease quantity',
                    onPressed: busy || quantity <= 1
                        ? null
                        : () => onQuantity(quantity - 1),
                    icon: const Icon(Icons.remove),
                  ),
                  Semantics(
                    liveRegion: true,
                    label: ar ? 'الكمية المختارة' : 'Selected quantity',
                    child: SizedBox(
                      width: 44,
                      child: Text('$quantity', textAlign: TextAlign.center),
                    ),
                  ),
                  IconButton(
                    tooltip: ar ? 'زيادة الكمية' : 'Increase quantity',
                    onPressed: busy || !selection.canAdd(quantity + 1)
                        ? null
                        : () => onQuantity(quantity + 1),
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
            ),
            if (selection.available != null && selection.availabilityKnown)
              Text(
                ar
                    ? 'المتاح: ${selection.available}'
                    : 'Available: ${selection.available}',
              ),
          ],
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: busy || !scopeReady || !selection.canAdd(quantity)
              ? null
              : onAdd,
          icon: busy
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.shopping_bag_outlined),
          label: Text(
            busy
                ? (ar ? 'جارٍ تحديث السلة...' : 'Updating cart...')
                : s.addToCart,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          ar
              ? 'تُراجع الأسعار والتوفر وتكاليف التوصيل قبل تأكيد الطلب. الإضافة إلى السلة لا تحجز المخزون.'
              : 'Prices, availability and delivery fees are reviewed before order confirmation. Adding to cart does not reserve stock.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}

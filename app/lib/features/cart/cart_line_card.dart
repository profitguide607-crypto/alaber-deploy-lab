part of 'cart_screen.dart';

class _CartLineCard extends StatelessWidget {
  const _CartLineCard({
    required this.item,
    required this.index,
    required this.currency,
    required this.unitPrice,
    required this.lineTotal,
    required this.busy,
    required this.onDecrease,
    required this.onIncrease,
    required this.onRemove,
  });

  final Map<String, dynamic> item;
  final int index;
  final String currency;
  final int unitPrice;
  final int lineTotal;
  final bool busy;
  final VoidCallback onDecrease;
  final VoidCallback onIncrease;
  final VoidCallback onRemove;

  String get _imageUrl {
    final raw = (item['image_url'] ?? item['product_image'] ?? item['image'])
        ?.toString();
    if (raw != null && raw.isNotEmpty) return raw;
    return ''; // A product image must be explicitly supplied by its owner.
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final available = (item['available'] as num?)?.toInt() ?? 0;
    final name = (item['product_name'] ?? '').toString();
    final variant = (item['variant_name'] ?? '').toString();
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 64,
              height: 64,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: ColoredBox(
                  color: Colors.white,
                  child: CatalogImageView(
                    url: _imageUrl,
                    fit: BoxFit.contain,
                    cacheWidth: 192,
                    cacheHeight: 192,
                    fallback: Icon(
                      Icons.image_not_supported_outlined,
                      size: 18,
                      color: theme.colorScheme.outline,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          variant.isEmpty ? name : '$name · $variant',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: busy ? null : onRemove,
                        visualDensity: VisualDensity.standard,
                        tooltip: context.strings.remove,
                        icon: Icon(
                          Icons.delete_outline,
                          size: 20,
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    context.strings.isArabic
                        ? 'سعر الوحدة: $_moneyShort · ${context.strings.available}: $available'
                        : 'Unit price: $_moneyShort · ${context.strings.available}: $available',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.outline,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _StepperButton(
                        icon: Icons.remove,
                        color: const Color(0xFFB45309),
                        tooltip: context.strings.decreaseQuantity,
                        onTap: busy ? null : onDecrease,
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          '${item['quantity'] ?? 1}',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      _StepperButton(
                        icon: Icons.add,
                        color: const Color(0xFF15803D),
                        tooltip: context.strings.increaseQuantity,
                        onTap: busy ? null : onIncrease,
                      ),
                      const Spacer(),
                      Text(
                        _moneyFull,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String get _moneyShort =>
      CatalogMoney2(unitPrice, currency).format(arabic: false);
  String get _moneyFull =>
      CatalogMoney2(lineTotal, currency).format(arabic: false);
}

class _StepperButton extends StatelessWidget {
  const _StepperButton({
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });
  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final effectiveColor = Theme.of(context).brightness == Brightness.dark
        ? (icon == Icons.add
              ? const Color(0xFF86EFAC)
              : const Color(0xFFFDBA74))
        : color;
    return Semantics(
      button: true,
      label: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: onTap == null
                ? Theme.of(context).colorScheme.surfaceContainerHighest
                : effectiveColor.withValues(alpha: 0.12),
            border: Border.all(color: effectiveColor.withValues(alpha: 0.35)),
          ),
          child: Icon(
            icon,
            size: 18,
            color: onTap == null ? Colors.grey : effectiveColor,
          ),
        ),
      ),
    );
  }
}

/// لوحة التأكيد: بيانات العميل، نطاق التوصيل من سياسة الإدارة، وسيلة الدفع،
/// ثم زر واحد فقط لإرسال الطلب إلى لوحة الموافقات.

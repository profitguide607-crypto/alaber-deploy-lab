import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/localization/app_strings.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'catalog_image_view.dart';
import 'catalog_repository.dart';
import 'store_favorites.dart';
import 'store_product_density.dart';

class StoreCategoriesRow extends ConsumerWidget {
  const StoreCategoriesRow({
    super.key,
    required this.selected,
    required this.onSelected,
  });
  final String? selected;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(categoriesProvider);
    return categories.when(
      loading: () =>
          const SizedBox(height: 44, child: LinearProgressIndicator()),
      error: (error, _) => TextButton.icon(
        onPressed: () => ref.invalidate(categoriesProvider),
        icon: const Icon(Icons.refresh),
        label: Text(context.strings.retry),
      ),
      data: (items) => SizedBox(
        height: 44,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(
                label: Text(context.strings.categories),
                selected: selected == null,
                onSelected: (_) => onSelected(null),
              ),
            ),
            for (final item in items)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: ChoiceChip(
                  label: Text(item.nameFor(context.strings.isArabic)),
                  selected: selected == item.slug,
                  onSelected: (_) =>
                      onSelected(selected == item.slug ? null : item.slug),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class StoreProductCard extends ConsumerWidget {
  const StoreProductCard({
    super.key,
    required this.product,
    this.density = StoreProductDensity.standard,
  });
  final StoreProduct product;
  final StoreProductDensity density;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final units =
        ref.watch(currenciesProvider).asData?.value ?? const <CurrencyUnit>[];
    final unit = units
        .where(
          (u) =>
              u.code == product.currency &&
              u.minorUnit >= 0 &&
              u.minorUnit <= 4,
        )
        .firstOrNull;
    final price = product.priceMinor == null || unit == null
        ? '—'
        : unit.format(product.priceMinor!);
    final palette = Theme.of(context).colorScheme.primary;
    final userId = ref.watch(sessionProvider).asData?.value?.id;
    final companyId = ref.watch(selectedCompanyProvider);
    final favoriteKey = storeFavoritesKey(userId, companyId);
    final favoriteItems = ref.watch(storeFavoritesProvider(favoriteKey));
    final isFavorite =
        favoriteItems.asData?.value.any((item) => item['id'] == product.id) ??
        false;
    final theme = Theme.of(context);
    return Semantics(
      button: !product.isCached,
      label: product.nameFor(context.strings.isArabic),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: product.isCached
              ? null
              : () => context.push(
                  '/product/${Uri.encodeComponent(product.slug)}',
                ),
          child: Padding(
            padding: EdgeInsets.all(
              density == StoreProductDensity.compact
                  ? 8
                  : density == StoreProductDensity.large
                  ? 16
                  : 12,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(
                  aspectRatio: density == StoreProductDensity.compact
                      ? 5 / 4
                      : density == StoreProductDensity.large
                      ? 1
                      : 4 / 3,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: palette.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Semantics(
                        image: true,
                        label: product.imageAlt?.trim().isNotEmpty == true
                            ? product.imageAlt!.trim()
                            : product.nameFor(context.strings.isArabic),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            CatalogImageView(
                              url: product.imageUrl,
                              fit: BoxFit.contain,
                              cacheWidth: 640,
                              cacheHeight: 480,
                              fallback: Icon(
                                product.imageUrl == null ||
                                        product.imageUrl!.isEmpty
                                    ? Icons.image_outlined
                                    : Icons.broken_image_outlined,
                                size: 42,
                                color: palette,
                              ),
                            ),
                            if (!product.isCached)
                              PositionedDirectional(
                                top: 2,
                                end: 2,
                                child: Material(
                                  color: theme.colorScheme.surface.withValues(
                                    alpha: .92,
                                  ),
                                  shape: const CircleBorder(),
                                  child: IconButton(
                                    visualDensity: VisualDensity.compact,
                                    tooltip: context.strings.isArabic
                                        ? (isFavorite
                                              ? 'إزالة من المفضلة'
                                              : 'إضافة للمفضلة')
                                        : (isFavorite
                                              ? 'Remove favorite'
                                              : 'Add to favorites'),
                                    onPressed: () => toggleStoreFavorite(
                                      ref,
                                      favoriteKey,
                                      product,
                                    ),
                                    icon: Icon(
                                      isFavorite
                                          ? Icons.favorite
                                          : Icons.favorite_border,
                                      color: isFavorite
                                          ? Colors.redAccent
                                          : theme.colorScheme.onSurface,
                                      size: 19,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  height: density == StoreProductDensity.compact ? 4 : 8,
                ),
                if (product.category != null || product.brandName != null)
                  Text(
                    [
                      if (product.category != null) product.category!,
                      if (product.brandName != null) product.brandName!,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall,
                  ),
                const SizedBox(height: 3),
                Text(
                  product.nameFor(context.strings.isArabic),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 5),
                Text(
                  price,
                  style: TextStyle(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        product.sku,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        !product.availabilityKnown
                            ? context.strings.stockUnknown
                            : product.inStock
                            ? context.strings.inStock
                            : context.strings.outOfStock,
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: !product.availabilityKnown
                              ? theme.colorScheme.onSurfaceVariant
                              : product.inStock
                              ? (theme.brightness == Brightness.dark
                                    ? const Color(0xFF8FE0B5)
                                    : Colors.green.shade700)
                              : (theme.brightness == Brightness.dark
                                    ? const Color(0xFFFFB4AB)
                                    : Colors.red.shade700),
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                if (product.isCached)
                  Text(
                    context.strings.cachedDescriptionOnly,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall,
                  ),
                if (!product.isCached)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            context.strings.isArabic
                                ? 'عرض التفاصيل'
                                : 'View details',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                        Icon(
                          context.strings.isArabic
                              ? Icons.chevron_left
                              : Icons.chevron_right,
                          size: 18,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class StoreInlineError extends StatelessWidget {
  const StoreInlineError({
    super.key,
    required this.message,
    required this.retry,
  });
  final String message;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(message)),
      TextButton(onPressed: retry, child: Text(context.strings.retry)),
    ],
  );
}

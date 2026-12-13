import '../../modules/assistant/chat_engine/presentation/product_chat_share.dart';
import '../../core/widgets/cart_feedback_notice.dart';
import '../../core/widgets/header_tools.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/localization/app_strings.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../cart/commerce_repository.dart';
import 'catalog_repository.dart';
import 'catalog_product_media.dart';
import 'product_purchase_controls.dart';
import 'product_purchase_selection.dart';
import 'package:app/core/widgets/status_snack.dart';

final productDetailProvider =
    FutureProvider.family<Map<String, dynamic>, ProductScope>(
      (ref, scope) => ref
          .watch(catalogRepositoryProvider)
          .product(
            scope.slug,
            companyId: scope.companyId,
            warehouseId: scope.warehouseId,
          ),
    );

class ProductScope {
  const ProductScope(this.slug, this.companyId, this.warehouseId);
  final String slug;
  final String? companyId, warehouseId;
  @override
  bool operator ==(Object other) =>
      other is ProductScope &&
      other.slug == slug &&
      other.companyId == companyId &&
      other.warehouseId == warehouseId;
  @override
  int get hashCode => Object.hash(slug, companyId, warehouseId);
}

class ProductDetailScreen extends ConsumerStatefulWidget {
  const ProductDetailScreen({required this.slug, super.key});
  final String slug;
  @override
  ConsumerState<ProductDetailScreen> createState() =>
      _ProductDetailScreenState();
}

class _ProductDetailScreenState extends ConsumerState<ProductDetailScreen> {
  String? _variantId;
  ProductScope? _scope;
  int _quantity = 1, _generation = 0;
  bool _adding = false;

  void _syncScope(ProductScope scope) {
    if (_scope == scope) return;
    _scope = scope;
    _variantId = null;
    _quantity = 1;
    _generation++;
    _adding = false;
  }

  ProductPurchaseSelection _selection(
    Map<String, dynamic> product,
    List<CurrencyUnit> units,
  ) {
    final variants = (product['variants'] as List? ?? const [])
        .whereType<Map>()
        .map((v) => Map<String, dynamic>.from(v))
        .toList();
    final chosen =
        variants.where((v) => v['id'] == _variantId).firstOrNull ??
        variants
            .where(
              (v) => ProductPurchaseSelection(
                product: product,
                variant: v,
                units: units,
              ).canAdd(1),
            )
            .firstOrNull ??
        variants.firstOrNull;
    return ProductPurchaseSelection(
      product: product,
      variant: chosen,
      units: units,
      maxQuantity: ref.read(sessionProvider).asData?.value?.isLocalOnly == true
          ? 9007199254740991
          : 100,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scope = ProductScope(
      widget.slug,
      ref.watch(selectedCompanyProvider),
      ref.watch(selectedWarehouseProvider),
    );
    _syncScope(scope);
    final state = ref.watch(productDetailProvider(scope));
    final units =
        ref.watch(currenciesProvider).asData?.value ?? const <CurrencyUnit>[];
    final s = context.strings;
    return Scaffold(
      appBar: AppBar(
        title: Text(s.store),
        actions: [
          if (state.asData?.value case final Map<String, dynamic> product)
            ProductChatShare(product: product),
          const HeaderTools(),
          IconButton(
            tooltip: s.store,
            onPressed: () =>
                context.canPop() ? context.pop() : context.go('/catalog'),
            icon: const Icon(Icons.storefront_outlined),
          ),
          IconButton(
            tooltip: s.cart,
            onPressed: () => context.go('/cart'),
            icon: const Icon(Icons.shopping_bag_outlined),
          ),
        ],
      ),
      body: state.when(
        loading: () => Center(
          child: Semantics(
            label: s.isArabic
                ? 'تحميل تفاصيل المنتج'
                : 'Loading product details',
            child: const CircularProgressIndicator(),
          ),
        ),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off_outlined, size: 40),
                const SizedBox(height: 12),
                Text(s.networkError, textAlign: TextAlign.center),
                TextButton.icon(
                  onPressed: () => ref.invalidate(productDetailProvider(scope)),
                  icon: const Icon(Icons.refresh),
                  label: Text(s.retry),
                ),
              ],
            ),
          ),
        ),
        data: (product) => LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 800;
            final selection = _selection(product, units);
            final information = _information(product, selection, scope);
            final references = <String>{
              if (product['image_url'] is String &&
                  '${product['image_url']}'.isNotEmpty)
                '${product['image_url']}',
              for (final item in [
                ...(product['images'] as List? ?? const []),
                ...(product['album'] as List? ?? const []),
              ].whereType<Map>())
                if ((item['url'] ?? item['ref']) is String &&
                    '${item['url'] ?? item['ref']}'.isNotEmpty)
                  '${item['url'] ?? item['ref']}',
            }.toList();
            final media = Semantics(
              label: _name(product),
              image: true,
              child: CatalogProductMedia(
                references: references,
                videoUrl: product['video_url']?.toString() ?? '',
                height: wide ? 380 : 250,
              ),
            );
            return SingleChildScrollView(
              padding: EdgeInsets.all(constraints.maxWidth < 600 ? 16 : 28),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1200),
                  child: wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 6, child: media),
                            const SizedBox(width: 40),
                            Expanded(flex: 5, child: information),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            media,
                            const SizedBox(height: 24),
                            information,
                          ],
                        ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  String _name(Map<String, dynamic> p) {
    final ar = context.strings.isArabic;
    final primary = '${p[ar ? 'name_ar' : 'name_en'] ?? ''}'.trim();
    final fallback = '${p[ar ? 'name_en' : 'name_ar'] ?? ''}'.trim();
    return primary.isNotEmpty
        ? primary
        : fallback.isNotEmpty
        ? fallback
        : (ar ? 'منتج بلا اسم' : 'Unnamed product');
  }

  Widget _information(
    Map<String, dynamic> product,
    ProductPurchaseSelection selection,
    ProductScope scope,
  ) {
    final theme = Theme.of(context), s = context.strings;
    final variants = (product['variants'] as List? ?? const [])
        .whereType<Map>()
        .toList();
    final description =
        '${product[s.isArabic ? 'description_ar' : 'description_en'] ?? product[s.isArabic ? 'description_en' : 'description_ar'] ?? ''}'
            .trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if ('${product['category_name'] ?? ''}'.trim().isNotEmpty)
          Text(
            '${product['category_name']}',
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
        const SizedBox(height: 8),
        Semantics(
          header: true,
          child: Text(
            _name(product),
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        if ('${selection.source['sku'] ?? product['sku'] ?? ''}'
            .trim()
            .isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: SelectableText(
              '${selection.source['sku'] ?? product['sku']}',
              style: theme.textTheme.bodySmall,
            ),
          ),
        if (description.isNotEmpty) ...[
          Text(description),
          const SizedBox(height: 20),
        ],
        if (variants.isNotEmpty) ...[
          Text(s.productOptions, style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          RadioGroup<String>(
            groupValue: selection.id,
            onChanged: (v) {
              if (_adding) return;
              setState(() {
                _variantId = v;
                _quantity = 1;
              });
            },
            child: Column(
              children: [
                for (final v in variants)
                  RadioListTile<String>(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    value: '${v['id']}',
                    title: Text('${v['name'] ?? v['sku'] ?? ''}'),
                    subtitle: Text(
                      ProductPurchaseSelection(
                        product: product,
                        variant: Map<String, dynamic>.from(v),
                        units: selection.units,
                      ).formattedPrice,
                    ),
                    secondary: Icon(
                      (v['in_stock'] == true || v['in_stock'] == 1)
                          ? Icons.check_circle_outline
                          : Icons.remove_shopping_cart_outlined,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        ProductPurchaseControls(
          selection: selection,
          quantity: _quantity,
          busy: _adding,
          scopeReady: scope.companyId != null && scope.warehouseId != null,
          onQuantity: (q) => setState(() => _quantity = q),
          onAdd: () => _add(scope, selection),
        ),
      ],
    );
  }

  Future<void> _add(
    ProductScope scope,
    ProductPurchaseSelection reviewed,
  ) async {
    if (_adding || !reviewed.canAdd(_quantity)) return;
    final user = ref.read(sessionProvider).asData?.value;
    if (user == null) {
      context.go('/sign-in');
      return;
    }
    final generation = _generation, quantity = _quantity;
    if (scope != _scope ||
        scope.companyId == null ||
        scope.warehouseId == null) {
      return;
    }
    final current = ref.read(productDetailProvider(scope)).asData?.value;
    final units = ref.read(currenciesProvider).asData?.value;
    if (current == null || units == null) return;
    final selected = _selection(current, units);
    if (selected.id != reviewed.id ||
        selected.priceMinor != reviewed.priceMinor ||
        selected.currency != reviewed.currency ||
        !selected.canAdd(quantity)) {
      ref.invalidate(productDetailProvider(scope));
      return;
    }
    setState(() => _adding = true);
    try {
      await ref
          .read(commerceRepositoryProvider)
          .addToCart(
            variantId: selected.id,
            quantity: quantity,
            companyId: scope.companyId!,
            warehouseId: scope.warehouseId!,
            productName: _name(current),
            imageUrl: current['image_url']?.toString(),
            priceMinor: selected.priceMinor,
            currency: selected.currency,
          );
      ref.invalidate(cartProvider);
      if (!mounted ||
          generation != _generation ||
          scope != _scope ||
          ref.read(selectedCompanyProvider) != scope.companyId ||
          ref.read(selectedWarehouseProvider) != scope.warehouseId ||
          !identical(user, ref.read(sessionProvider).asData?.value)) {
        return;
      }
      final s = context.strings;
      CartFeedbackNotice.show(
        context,
        s.isArabic
            ? 'حُدّثت كمية المنتج في السلة إلى $quantity.'
            : 'Cart quantity updated to $quantity.',
      );
    } catch (_) {
      if (!mounted || generation != _generation) return;
      showAutoSnack(context, context.strings.isArabic
                ? 'تعذر تحديث السلة. راجع الاتصال وحالة المزامنة ثم أعد المحاولة.'
                : 'Unable to update the cart. Check connectivity and sync status before retrying.',);
    } finally {
      if (mounted && generation == _generation) setState(() => _adding = false);
    }
  }
}

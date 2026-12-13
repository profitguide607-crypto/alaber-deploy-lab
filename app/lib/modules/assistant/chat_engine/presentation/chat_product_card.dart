import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/session/session_providers.dart';
import '../../../../core/routing/app_preferences.dart';
import '../../../../features/catalog/product_detail_screen.dart';
import '../../../../features/catalog/catalog_repository.dart';
import '../../../../features/catalog/catalog_image_view.dart';
import '../../../../features/catalog/product_purchase_selection.dart';
import '../../../../features/cart/commerce_repository.dart';
import 'package:app/core/widgets/status_snack.dart';

class ChatProductCard extends ConsumerStatefulWidget {
  const ChatProductCard({required this.productId, super.key});
  final String productId;
  @override
  ConsumerState<ChatProductCard> createState() => _ChatProductCardState();
}

class _ChatProductCardState extends ConsumerState<ChatProductCard> {
  bool busy = false;
  @override
  Widget build(BuildContext context) {
    final company = ref.watch(selectedCompanyProvider),
        warehouse = ref.watch(selectedWarehouseProvider),
        scope = ProductScope(widget.productId, company, warehouse),
        state = ref.watch(productDetailProvider(scope)),
        units = ref.watch(currenciesProvider).asData?.value;
    return state.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(12),
        child: Text('جارٍ قراءة بطاقة المنتج…'),
      ),
      error: (_, _) => const Text('المنتج غير متاح في نطاقك الحالي.'),
      data: (p) {
        final variants = (p['variants'] as List? ?? [])
            .whereType<Map>()
            .map((v) => Map<String, dynamic>.from(v))
            .toList();
        final selection = ProductPurchaseSelection(
          product: p,
          variant: variants.length == 1
              ? variants.single
              : variants.isEmpty
              ? p
              : null,
          units: units ?? [],
        );
        final canAdd =
            variants.length <= 1 &&
            selection.canAdd(1) &&
            company != null &&
            warehouse != null;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (p['image_url'] is String)
                  SizedBox(
                    height: 110,
                    child: CatalogImageView(
                      url: '${p['image_url']}',
                      fit: BoxFit.contain,
                      fallback: const Icon(Icons.image_not_supported_outlined),
                    ),
                  ),
                Text(
                  '${p['name_ar'] ?? p['name_en'] ?? ''}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Text(selection.formattedPrice),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: () => context.push(
                        '/product/${Uri.encodeComponent(widget.productId)}',
                      ),
                      child: const Text('عرض المنتج'),
                    ),
                    FilledButton(
                      onPressed: busy
                          ? null
                          : canAdd
                          ? () async {
                              final user = ref
                                  .read(sessionProvider)
                                  .asData
                                  ?.value;
                              if (user == null || user.isGuest) return;
                              setState(() => busy = true);
                              try {
                                await ref
                                    .read(commerceRepositoryProvider)
                                    .addToCart(
                                      variantId: selection.id,
                                      quantity: 1,
                                      companyId: company,
                                      warehouseId: warehouse,
                                      productName: '${p['name_ar'] ?? ''}',
                                      imageUrl: p['image_url']?.toString(),
                                      priceMinor: selection.priceMinor,
                                      currency: selection.currency,
                                    );
                                if (context.mounted &&
                                    identical(
                                      user,
                                      ref.read(sessionProvider).asData?.value,
                                    )) {
                                  showAutoSnack(context, 'أضيف للسلة؛ لم يُعتمد طلب أو دفع.',);
                                }
                              } catch (_) {
                                if (context.mounted) {
                                  showAutoSnack(context, 'تعذرت الإضافة. راجع التوفر والخيارات من بطاقة المنتج.',);
                                }
                              } finally {
                                if (mounted) setState(() => busy = false);
                              }
                            }
                          : () => context.push(
                              '/product/${Uri.encodeComponent(widget.productId)}',
                            ),
                      child: Text(
                        canAdd ? 'أضف للسلة' : 'اختيار المقاس ثم الإضافة',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

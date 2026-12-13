import 'package:phone_numbers_parser/phone_numbers_parser.dart';

import '../../core/widgets/international_phone_field.dart';
import 'checkout_saved_address_picker.dart';
import '../../core/widgets/header_tools.dart';
import '../shipping/delivery_categories_repository.dart';
import '../../core/database/local_entity_store.dart';
import '../accounting/local_sales_tax.dart';
import '../../core/database/local_database.dart';
import '../shipping/delivery_categories.dart';
import '../customers/contact_identity.dart';
import 'checkout_identity_fields.dart';
import 'checkout_payment_fields.dart';
import 'checkout_delivery_picker.dart';
import '../catalog/engine/catalog_engine_models.dart';
import '../../core/session/session_providers.dart';
import '../../core/routing/app_preferences.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/localization/app_strings.dart';
import '../catalog/catalog_image_view.dart';
import '../catalog/catalog_repository.dart';
import 'commerce_repository.dart';
import 'delivery_policy.dart';
import 'package:app/core/widgets/status_snack.dart';

part 'cart_line_card.dart';
part 'cart_checkout_panel.dart';
part 'cart_checkout_review.dart';
part 'cart_local_tax_review.dart';

/// صفحة السلة: مصدر واحد للحقيقة (السجل المحلي)، ومسار واحد لتأكيد الطلب.
/// لا يوجد زرّان للإرسال ولا حقل يحدّد فيه العميل سعر التوصيل: السعر يأتي
/// من سياسة التوصيل التي تديرها الإدارة، والعميل يختار نطاق موقعه فقط.
class CartScreen extends ConsumerWidget {
  const CartScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    return Scaffold(
      appBar: AppBar(
        actions: const [HeaderTools()],
        title: Text(context.strings.cart),
      ),
      body: cart.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _Message(
          message: context.strings.networkError,
          retry: () => ref.invalidate(cartProvider),
        ),
        data: (items) =>
            items.isEmpty ? const _EmptyCart() : _CartBody(items: items),
      ),
    );
  }
}

class _EmptyCart extends StatelessWidget {
  const _EmptyCart();
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.shopping_bag_outlined,
            size: 56,
            color: Theme.of(context).colorScheme.outline,
          ),
          const SizedBox(height: 12),
          Text(context.strings.empty, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton.tonal(
            onPressed: () => context.go('/catalog'),
            child: Text(context.strings.isArabic ? 'المتجر' : 'Store'),
          ),
        ],
      ),
    ),
  );
}

class _CartBody extends ConsumerStatefulWidget {
  const _CartBody({required this.items});
  final List<Map<String, dynamic>> items;
  @override
  ConsumerState<_CartBody> createState() => _CartBodyState();
}

class _CartBodyState extends ConsumerState<_CartBody> {
  final Set<String> _busyLines = {};

  List<Map<String, dynamic>> get _items => widget.items;

  static String _money(int value, String code) =>
      CatalogMoney2(value, code).format(arabic: false);

  int _lineTotal(Map<String, dynamic> item) =>
      ((item['unit_price_minor'] as num?)?.toInt() ?? 0) *
      ((item['quantity'] as num?)?.toInt() ?? 1);

  Future<void> _changeQuantity(Map<String, dynamic> item, int delta) async {
    final variantId = item['variant_id'].toString();
    final current = (item['quantity'] as num?)?.toInt() ?? 1;
    final next = current + delta;
    if (next < 1) {
      await _remove(item);
      return;
    }
    final available = (item['available'] as num?)?.toInt() ?? 0;
    if (available > 0 && next > available) {
      _toast(context.strings.isArabic
          ? 'المتاح من هذا الصنف $available فقط.'
          : 'Only $available units are available.');
      return;
    }
    final companyId = item['company_id']?.toString();
    final warehouseId = item['warehouse_id']?.toString();
    if (companyId == null || warehouseId == null) {
      _toast(context.strings.isArabic
          ? 'تعذر تحديد الشركة أو المستودع لهذا الصنف.'
          : 'Could not identify this item’s company or warehouse.');
      return;
    }
    setState(() => _busyLines.add(variantId));
    try {
      await ref
          .read(commerceRepositoryProvider)
          .setQuantity(
            variantId: variantId,
            quantity: next,
            companyId: companyId,
            warehouseId: warehouseId,
          );
      ref.invalidate(cartProvider);
    } catch (_) {
      if (mounted) _toast(context.strings.networkError);
    } finally {
      if (mounted) setState(() => _busyLines.remove(variantId));
    }
  }

  Future<void> _remove(Map<String, dynamic> item) async {
    final variantId = item['variant_id'].toString();
    setState(() => _busyLines.add(variantId));
    try {
      await ref.read(commerceRepositoryProvider).remove(variantId);
      ref.invalidate(cartProvider);
    } catch (_) {
      if (mounted) _toast(context.strings.networkError);
    } finally {
      if (mounted) setState(() => _busyLines.remove(variantId));
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    showAutoSnack(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtotal = cartSubtotalMinor(_items) ?? 0;
    final currency = _items.first['currency']?.toString() ?? 'YER';
    final intact = _items.every(
      (item) =>
          item['company_id']?.toString() ==
              _items.first['company_id']?.toString() &&
          item['warehouse_id']?.toString() ==
              _items.first['warehouse_id']?.toString(),
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        for (final item in _items)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _CartLineCard(
              item: item,
              index: _items.indexOf(item) + 1,
              currency: currency,
              unitPrice: (item['unit_price_minor'] as num?)?.toInt() ?? 0,
              lineTotal: _lineTotal(item),
              busy: _busyLines.contains(item['variant_id'].toString()),
              onDecrease: () => _changeQuantity(item, -1),
              onIncrease: () => _changeQuantity(item, 1),
              onRemove: () => _remove(item),
            ),
          ),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest.withValues(
              alpha: 0.55,
            ),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Text(
                '${_items.length} · ${context.strings.cart}',
                style: theme.textTheme.bodyMedium,
              ),
              const Spacer(),
              Text(
                _money(subtotal, currency),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
        if (!intact) ...[
          const SizedBox(height: 10),
          Text(
            context.strings.cartContextMismatch,
            style: TextStyle(color: theme.colorScheme.error, fontSize: 12),
          ),
        ],
        const SizedBox(height: 14),
        _CheckoutPanel(
          // Identity/context changes must not retain another customer's
          // contact, address, bank reference or selected delivery category.
          key: ValueKey((
            ref.watch(sessionProvider).asData?.value?.id,
            _items.first['company_id'],
            _items.first['warehouse_id'],
            currency,
          )),
          items: _items,
          subtotalMinor: subtotal,
          currency: currency,
          enabled: intact,
        ),
      ],
    );
  }
}

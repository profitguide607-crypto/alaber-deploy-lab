import '../../core/widgets/header_tools.dart';
import 'sales_aftercare_panel.dart';
import 'customer_return_request.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/localization/app_strings.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../cart/commerce_repository.dart';
import '../catalog/catalog_repository.dart';
import '../payments/customer_payment_proof_section.dart';
import 'invoice_download_actions.dart';
import 'local_order_receipt.dart';
import 'order_tracking_screen.dart';
import 'customer_receipt_screen.dart';
import 'order_status_presentation.dart';
import 'package:app/core/widgets/status_snack.dart';

class OrdersScreen extends ConsumerWidget {
  const OrdersScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(ordersProvider);
    final currencies =
        ref.watch(currenciesProvider).asData?.value ?? const <CurrencyUnit>[];
    return Scaffold(
      appBar: AppBar(
        actions: const [HeaderTools()],
        title: Text(context.strings.orders),
      ),
      body: orders.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _Retry(
          message: context.strings.networkError,
          onRetry: () => ref.invalidate(ordersProvider),
        ),
        data: (items) => items.isEmpty
            ? Center(child: Text(context.strings.empty))
            : RefreshIndicator(
                onRefresh: () async => ref.invalidate(ordersProvider),
                child: ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final order = items[index];
                    final amount = (order['total_minor'] as num?)?.toInt();
                    final code = order['currency']?.toString();
                    final formatted = amount == null || code == null
                        ? '—'
                        : currencies
                                  .where((unit) => unit.code == code)
                                  .firstOrNull
                                  ?.format(amount) ??
                              '—';
                    return Card(
                      child: ListTile(
                        leading: const Icon(Icons.receipt_long_outlined),
                        title: Text(
                          '${context.strings.order} ${order['order_number'] ?? ''}',
                        ),
                        subtitle: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerLow,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                orderStatusLabel(
                                  '${order['status'] ?? ''}',
                                  arabic: context.strings.isArabic,
                                ),
                                style: Theme.of(context).textTheme.labelMedium,
                              ),
                            ),
                            Text(formatted),
                          ],
                        ),
                        trailing: Icon(
                          context.strings.isArabic
                              ? Icons.chevron_left
                              : Icons.chevron_right,
                        ),
                        onTap: () => context.push('/orders/${order['id']}'),
                      ),
                    );
                  },
                ),
              ),
      ),
    );
  }
}

class OrderDetailScreen extends ConsumerWidget {
  const OrderDetailScreen({required this.orderId, super.key});
  final String orderId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = ref.watch(orderDetailProvider(orderId));
    final arabic = context.strings.isArabic;
    return Scaffold(
      appBar: AppBar(
        actions: const [HeaderTools()],
        title: Text(context.strings.order),
      ),
      body: result.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _Retry(
          message: context.strings.networkError,
          onRetry: () => ref.invalidate(orderDetailProvider(orderId)),
        ),
        data: (order) {
          final shipmentValue = order['shipment'];
          final shipment = shipmentValue is Map
              ? shipmentValue.cast<String, dynamic>()
              : null;
          final shipmentEvents = (shipment?['events'] as List? ?? const [])
              .whereType<Map>()
              .map((event) => event.cast<String, dynamic>())
              .toList();
          final companyId = order['company_id']?.toString() ?? '';
          final session = ref.watch(sessionProvider).asData?.value;
          final networkSettings = ref.watch(networkSettingsProvider);
          final canManageOrders =
              session != null &&
              !session.isGuest &&
              (session.isWorkspaceOwner ||
                  !session.hasRoleFor(companyId, 'customer')) &&
              session.hasPermissionFor(companyId, 'orders:write');
          final canReadInvoice =
              session?.hasPermissionFor(companyId, 'accounting:read') ?? false;
          final invoiceId = order['sales_invoice_id']?.toString();
          final lines = (order['items'] as List? ?? const [])
              .whereType<Map>()
              .map((line) => line.cast<String, dynamic>())
              .toList();
          final currencies =
              ref.watch(currenciesProvider).asData?.value ??
              const <CurrencyUnit>[];
          final currencyCode = order['currency']?.toString() ?? '';
          final currency = currencies
              .where((item) => item.code == currencyCode)
              .firstOrNull;
          final totalMinor = (order['total_minor'] as num?)?.toInt();
          final quoteCode = order['quoted_currency']?.toString();
          final quoteMinor = (order['quoted_total_minor'] as num?)?.toInt();
          final quoteUnit = currencies
              .where((item) => item.code == quoteCode)
              .firstOrNull;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                '${order['order_number'] ?? ''}',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text('${context.strings.orderStatus}: ${order['status'] ?? ''}'),
              if (canManageOrders &&
                  canReadInvoice &&
                  ref.watch(selectedCompanyProvider) == companyId)
                SalesAftercarePanel(
                  key: ValueKey('aftercare:$companyId:$orderId:${session.id}'),
                  orderId: orderId,
                ),
              CustomerReturnRequestPanel(order: order, staffView: canManageOrders),
              if (canManageOrders)
                _StatusActions(
                  orderId: orderId,
                  status: order['status']?.toString() ?? '',
                ),
              if (shipment != null)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.strings.shipment,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          context.strings.shipmentStatus(
                            shipment['status']?.toString() ?? '',
                          ),
                        ),
                        for (final event in shipmentEvents)
                          Text(
                            '${context.strings.shipmentStatus(event['status']?.toString() ?? '')} · ${event['created_at'] ?? ''}',
                          ),
                        if (canManageOrders)
                          _ShipmentActions(
                            orderId: orderId,
                            status: shipment['status']?.toString() ?? '',
                          ),
                      ],
                    ),
                  ),
                ),
              Text(
                '${context.strings.orderTotal}: ${totalMinor == null ? '—' : currency?.format(totalMinor) ?? '—'}',
              ),
              if (quoteCode != null && quoteMinor != null)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.strings.orderQuote,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          quoteUnit?.format(quoteMinor) ??
                              '$quoteMinor $quoteCode',
                        ),
                        if (order['quote_rate_numerator'] != null &&
                            order['quote_rate_denominator'] != null)
                          Text(
                            '${context.strings.quoteRate}: ${order['quote_rate_numerator']}/${order['quote_rate_denominator']}',
                          ),
                        if (order['quote_rate_at'] != null)
                          Text(
                            '${context.strings.quoteRateAt}: ${order['quote_rate_at']}',
                          ),
                        const SizedBox(height: 6),
                        Text(
                          context.strings.quoteCurrencyHelp,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
              if (order['created_at'] != null)
                Text(order['created_at'].toString()),
              if (order['invoice_number'] != null)
                Text(
                  '${context.strings.invoice}: ${order['invoice_number']} · ${order['invoice_status']}',
                ),
              if (invoiceId != null &&
                  invoiceId.isNotEmpty &&
                  order['paid_minor'] is num &&
                  (session?.isLocalOnly == true ||
                      session?.hasRoleFor(companyId, 'customer') == true))
                CustomerPaymentProofSection(
                  companyId: companyId,
                  invoiceId: invoiceId,
                  invoiceStatus: order['invoice_status']?.toString() ?? '',
                  totalMinor: totalMinor ?? 0,
                  paidMinor: (order['paid_minor'] as num?)?.toInt() ?? 0,
                  currency: currencyCode,
                  onlineAllowed: networkSettings.allowsNetwork,
                  localMode: session?.isLocalOnly == true,
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.local_shipping_outlined),
                label: Text(arabic ? 'تتبع الطلب والاستلام' : 'Track order and receipt'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => OrderTrackingScreen(orderId: orderId),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                arabic
                    ? 'تنبيه: إيصال الطلب المحلي ليس فاتورة رسمية ولا يثبت الدفع، وخصوصاً عند بقاء الطلب معلّقاً.'
                    : 'Notice: a local order receipt is not an official invoice or proof of payment, especially while the order is pending.',
              ),
              const Divider(height: 28),
              for (final line in lines)
                _OrderLine(line: line, currency: currency),
              const SizedBox(height: 16),
              if (invoiceId != null &&
                  invoiceId.isNotEmpty &&
                  canReadInvoice &&
                  session?.isLocalOnly == false)
                InvoiceDownloadActions(
                  companyId: companyId,
                  invoiceId: invoiceId,
                ),
              LocalOrderReceiptActions(order: order),
            ],
          );
        },
      ),
    );
  }
}

class _StatusActions extends ConsumerStatefulWidget {
  const _StatusActions({required this.orderId, required this.status});
  final String orderId;
  final String status;
  @override
  ConsumerState<_StatusActions> createState() => _StatusActionsState();
}

class _StatusActionsState extends ConsumerState<_StatusActions> {
  bool _busy = false;
  List<String> get _next => switch (widget.status) {
    'pending' => const ['confirmed', 'cancelled'],
    'confirmed' => const ['processing', 'cancelled'],
    'processing' => const ['shipped'],
    'shipped' => const ['delivered'],
    _ => const [],
  };

  Future<void> _change(String status) async {
    setState(() => _busy = true);
    try {
      final order = ref.read(orderDetailProvider(widget.orderId)).asData?.value;
      if (status == 'delivered' &&
          order?['recognition_policy'] == 'on_receipt_v1') {
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => CustomerReceiptScreen(orderId: widget.orderId),
          ),
        );
        ref.invalidate(orderDetailProvider(widget.orderId));
        ref.invalidate(ordersProvider);
        return; // Cancellation is never reported as confirmed delivery.
      }
      await ref
          .read(commerceRepositoryProvider)
          .changeOrderStatus(widget.orderId, status);
      ref.invalidate(orderDetailProvider(widget.orderId));
      ref.invalidate(ordersProvider);
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, context.strings.networkError);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_next.isEmpty) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final status in _next)
              FilledButton.tonal(
                onPressed: _busy ? null : () => _change(status),
                child: Text(context.strings.orderAction(status)),
              ),
          ],
        ),
      ),
    );
  }
}

class _ShipmentActions extends ConsumerStatefulWidget {
  const _ShipmentActions({required this.orderId, required this.status});
  final String orderId;
  final String status;
  @override
  ConsumerState<_ShipmentActions> createState() => _ShipmentActionsState();
}

class _ShipmentActionsState extends ConsumerState<_ShipmentActions> {
  bool _busy = false;
  List<String> get _next => switch (widget.status) {
    'in_transit' => const ['delivery_failed'],
    'delivery_failed' => const ['in_transit'],
    _ => const [],
  };

  Future<void> _change(String status) async {
    setState(() => _busy = true);
    try {
      await ref
          .read(commerceRepositoryProvider)
          .changeShipmentStatus(widget.orderId, status);
      ref.invalidate(orderDetailProvider(widget.orderId));
      ref.invalidate(ordersProvider);
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, context.strings.networkError);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_next.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final status in _next)
          FilledButton.tonal(
            onPressed: _busy ? null : () => _change(status),
            child: Text(context.strings.shipmentAction(status)),
          ),
      ],
    );
  }
}

class _OrderLine extends StatelessWidget {
  const _OrderLine({required this.line, required this.currency});
  final Map<String, dynamic> line;
  final CurrencyUnit? currency;
  @override
  Widget build(BuildContext context) {
    final amount = (line['line_total_minor'] as num?)?.toInt();
    return ListTile(
      title: Text('${line['name_snapshot'] ?? line['sku_snapshot'] ?? ''}'),
      subtitle: Text('${context.strings.quantity}: ${line['quantity']}'),
      trailing: Text(amount == null ? '—' : currency?.format(amount) ?? '—'),
    );
  }
}

class _Retry extends StatelessWidget {
  const _Retry({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(message),
        TextButton(onPressed: onRetry, child: Text(context.strings.retry)),
      ],
    ),
  );
}

import '../../modules/assistant/chat_engine/presentation/chat_guest_link.dart';
import '../../core/widgets/header_tools.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../cart/commerce_repository.dart';
import 'customer_receipt_screen.dart';
import '../../core/localization/app_strings.dart';
import 'customer_return_request.dart';

class OrderTrackingScreen extends ConsumerWidget {
  const OrderTrackingScreen({required this.orderId, super.key});
  final String orderId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final arabic = context.strings.isArabic;
    return Scaffold(
    appBar: AppBar(
      actions: const [ChatGuestLink(), HeaderTools()],
      title: Text(arabic ? 'تتبع الطلب' : 'Track order'),
    ),
    body: ref
        .watch(orderDetailProvider(orderId))
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: TextButton(
              onPressed: () => ref.invalidate(orderDetailProvider(orderId)),
              child: Text(arabic ? 'إعادة المحاولة' : 'Retry'),
            ),
          ),
          data: (order) {
            if (order.isEmpty) {
              return Center(
                child: Text(
                  arabic
                      ? 'الطلب غير متاح لهذه الجلسة'
                      : 'This order is not available in this session',
                ),
              );
            }
            const stages = [
              'pending_approval',
              'approved',
              'preparing',
              'shipped',
              'delivered',
            ];
            final labels = arabic
                ? const [
                    'بانتظار الموافقة',
                    'تم الاعتماد',
                    'قيد التجهيز',
                    'في الطريق',
                    'تم الاستلام',
                  ]
                : const [
                    'Awaiting approval',
                    'Approved',
                    'Preparing',
                    'In transit',
                    'Received',
                  ];
            final status = '${order['status']}';
            final mapped = switch (status) {
              'pending' => 'pending_approval',
              'confirmed' => 'approved',
              'processing' => 'preparing',
              _ => status,
            };
            final index = stages.indexOf(mapped);
            return RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(orderDetailProvider(orderId));
                await ref.read(orderDetailProvider(orderId).future);
              },
              child: ListView(
                padding: const EdgeInsets.all(20),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  Text(
                    arabic
                    ? 'طلب ${order['order_number'] ?? orderId}'
                    : 'Order ${order['order_number'] ?? orderId}',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  if (index < 0) Text(arabic ? 'الحالة: $status' : 'Status: $status'),
                  for (var i = 0; i < stages.length; i++)
                    ListTile(
                      leading: Icon(
                        i <= index
                            ? Icons.check_circle
                            : Icons.radio_button_unchecked,
                        color: i <= index
                            ? Theme.of(context).colorScheme.primary
                            : null,
                      ),
                      title: Text(labels[i]),
                      subtitle: i == index
                          ? Text(arabic ? 'الحالة الحالية' : 'Current status')
                          : null,
                    ),
                  if (status == 'shipped')
                    FilledButton.icon(
                      icon: const Icon(Icons.inventory_2_outlined),
                      label: Text(arabic ? 'تأكيد الاستلام النهائي' : 'Confirm receipt'),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              CustomerReceiptScreen(orderId: orderId),
                        ),
                      ),
                    ),
                  CustomerReturnRequestPanel(order: order),
                  Text(
                    status == 'delivered'
                        ? (arabic
                              ? 'اكتملت متابعة هذا الطلب.'
                              : 'Tracking for this order is complete.')
                        : (arabic
                              ? 'متابعة الطلب متاحة ضمن جلسة الشراء. لا يلزم إنشاء كلمة مرور.'
                              : 'Order tracking is available in the purchase session. No password is required.'),
                  ),
                ],
              ),
            );
          },
        ),
  );
}
}

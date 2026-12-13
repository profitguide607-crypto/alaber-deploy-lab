import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'local_partner_service.dart';
import 'carrier_commission.dart';
import 'package:app/core/widgets/status_snack.dart';

class CarrierAssignmentAction extends ConsumerStatefulWidget {
  const CarrierAssignmentAction({
    required this.company,
    required this.orderId,
    required this.status,
    super.key,
  });
  final String company, orderId, status;
  @override
  ConsumerState<CarrierAssignmentAction> createState() =>
      _CarrierAssignmentActionState();
}

class _CarrierAssignmentActionState
    extends ConsumerState<CarrierAssignmentAction> {
  bool busy = false;
  @override
  Widget build(BuildContext context) {
    final service = ref.watch(localPartnerServiceProvider);
    if (!service.allowed(widget.company, 'carrier')) {
      return const SizedBox.shrink();
    }
    final contract = service.store.get(
      CarrierCommission.contractType,
      '${widget.company}:${widget.orderId}',
    );
    final accrued = service.store.get(
      CarrierCommission.settlementType,
      '${widget.company}:${widget.orderId}',
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (contract != null)
          Text(
            'شركة التوصيل: ${(contract['agreement'] as Map)['name']} · عمولة مثبتة: ${contract['amount_minor']} ${contract['currency']}${accrued == null ? ' — عند الاستلام' : ' — مستحق مرحّل دون دفع'}',
          ),
        if ({'approved', 'preparing'}.contains(widget.status))
          OutlinedButton.icon(
            onPressed: busy
                ? null
                : () async {
                    final rows = service.list(
                      widget.company,
                      'carrier',
                      activeOnly: true,
                    );
                    String? selected;
                    final choice = await showDialog<String>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('تعيين شركة التوصيل واتفاق العمولة'),
                        content: SizedBox(
                          width: 420,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                'تثبت نسخة الاتفاق لهذا الطلب قبل الشحن. لا يتغير إجمالي العميل ولا تنشأ دفعة. العمولة تستحق مرة واحدة عند تأكيد الاستلام المحلي.',
                              ),
                              if (rows.isEmpty)
                                const Text(
                                  'أضف شركة فعالة من إدارة شركات الشحن والتوصيل أولًا.',
                                ),
                              DropdownButtonFormField<String>(
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'شركة التوصيل',
                                ),
                                items: [
                                  for (final row in rows)
                                    DropdownMenuItem(
                                      value: '${row['id']}',
                                      child: Text(
                                        '${row['name']} · ${row['currency']}',
                                      ),
                                    ),
                                ],
                                onChanged: (v) => selected = v,
                              ),
                            ],
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('إلغاء'),
                          ),
                          FilledButton(
                            onPressed: rows.isEmpty
                                ? null
                                : () {
                                    if (selected != null) {
                                      Navigator.pop(ctx, selected);
                                    }
                                  },
                            child: const Text('تثبيت الاتفاق'),
                          ),
                        ],
                      ),
                    );
                    if (choice == null || !mounted) return;
                    setState(() => busy = true);
                    try {
                      await service.bindOrder(
                        widget.company,
                        widget.orderId,
                        choice,
                      );
                      if (mounted) setState(() {});
                    } catch (_) {
                      if (context.mounted) {
                        showAutoSnack(context, 'لم يُثبت الاتفاق؛ تحقق من حالة الطلب المحلي والعملة والصلاحيات والحسابات.',);
                      }
                    } finally {
                      if (mounted) setState(() => busy = false);
                    }
                  },
            icon: const Icon(Icons.local_shipping_outlined),
            label: const Text('شركة التوصيل وعمولتها'),
          ),
      ],
    );
  }
}

import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';
import 'delivery_policy.dart';

/// Only approved tiers supplied by the existing shipping repository are shown.
/// Missing/stale selection stays null; no first-tier or zero-fee fallback.
class CheckoutDeliveryPicker extends StatelessWidget {
  const CheckoutDeliveryPicker({
    super.key,
    required this.tiers,
    required this.selected,
    required this.enabled,
    required this.formatFee,
    required this.onChanged,
  });
  final List<DeliveryTier> tiers;
  final String? selected;
  final bool enabled;
  final String Function(int) formatFee;
  final ValueChanged<String?> onChanged;
  @override
  Widget build(BuildContext context) {
    final ar = context.strings.isArabic;
    final value = tiers.where((t) => t.id == selected).firstOrNull?.id;
    return DropdownButtonFormField<String>(
      key: ValueKey((
        value,
        Object.hashAll(tiers.map((t) => (t.id, t.feeMinor, t.label))),
      )),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
        prefixIcon: const Icon(Icons.local_shipping_outlined),
        labelText: ar ? 'فئة التوصيل المعتمدة' : 'Approved delivery category',
        hintText: ar ? 'اختر فئة التوصيل' : 'Select delivery category',
        helperText: ar
            ? 'الرسوم من إدارة الشحن وتُضاف مرة واحدة إلى الإجمالي.'
            : 'Fees come from shipping management and are added once to the total.',
      ),
      items: [
        for (final tier in tiers)
          DropdownMenuItem(
            value: tier.id,
            child: Text(
              '${tier.label} · ${formatFee(tier.feeMinor)}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: enabled && tiers.isNotEmpty ? onChanged : null,
    );
  }
}

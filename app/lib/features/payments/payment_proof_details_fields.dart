import 'package:flutter/material.dart';

import '../../core/formatting/financial_numbers.dart';
import '../../core/widgets/image_reference_field.dart';
import '../catalog/catalog_image_view.dart';

/// Reused by checkout and issued-invoice proof submission. No automatic scan,
/// bank confirmation or cloud upload is implied by a customer-selected image.
class PaymentProofDetailsFields extends StatelessWidget {
  const PaymentProofDetailsFields({
    super.key,
    required this.sender,
    required this.attachment,
    required this.enabled,
    this.requireSender = false,
    this.requireAttachment = false,
    this.qrImage = '',
    this.amount,
    this.minorUnit = 0,
    this.outstanding = 0,
    this.currency = '',
  });
  final TextEditingController sender, attachment;
  final TextEditingController? amount;
  final bool enabled, requireSender, requireAttachment;
  final String qrImage, currency;
  final int minorUnit, outstanding;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (qrImage.isNotEmpty)
        SizedBox(
          height: 160,
          child: CatalogImageView(
            url: qrImage,
            fallback: const Icon(Icons.broken_image_outlined),
            fit: BoxFit.contain,
            semanticLabel: 'صورة QR التي نشرتها الشركة',
          ),
        ),
      if (amount != null)
        TextFormField(
          controller: amount,
          enabled: enabled,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FinancialInputFormatter(decimals: minorUnit)],
          decoration: InputDecoration(
            labelText: 'مبلغ إشعار التحويل ($currency)',
            hintText: 'اتركه فارغاً لكامل الرصيد',
          ),
          validator: (v) {
            if ((v ?? '').trim().isEmpty) return null;
            try {
              final n = FinancialNumbers.parseMinor(v!, minorUnit);
              if (n > 0 && n <= outstanding) return null;
            } catch (_) {
              /* Reject invalid financial input. */
            }
            return 'أدخل مبلغاً موجباً لا يتجاوز الرصيد المستحق';
          },
        ),
      TextFormField(
        controller: sender,
        enabled: enabled,
        maxLength: 160,
        decoration: InputDecoration(
          labelText: requireSender
              ? 'حساب المرسل (مطلوب)'
              : 'حساب المرسل (اختياري)',
          hintText: 'حسابك الذي أُرسل منه التحويل',
          counterText: '',
        ),
        validator: (v) => requireSender && (v?.trim().length ?? 0) < 2
            ? 'حساب المرسل مطلوب'
            : null,
      ),
      FormField<void>(
        validator: (_) => requireAttachment && attachment.text.isEmpty
            ? 'صورة إشعار التحويل مطلوبة'
            : null,
        builder: (state) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            IgnorePointer(
              ignoring: !enabled,
              child: ImageReferenceField(
                controller: attachment,
                allowLocal: true,
                label: 'صورة إشعار التحويل',
              ),
            ),
            if (state.hasError)
              Text(
                state.errorText!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
    ],
  );
}

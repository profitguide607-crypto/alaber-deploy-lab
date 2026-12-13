import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';

/// Manual attestation by a reviewer who checked the COMPANY statement. This is
/// explicitly not a bank API callback and does not treat an image as settlement.
class TransferArrivalDialog extends StatefulWidget {
  const TransferArrivalDialog({super.key, required this.destination});
  final String destination;
  @override
  State<TransferArrivalDialog> createState() => _ArrivalState();
}

class _ArrivalState extends State<TransferArrivalDialog> {
  final _reference = TextEditingController();
  bool _checked = false;
  @override
  void dispose() {
    _reference.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ar = context.strings.isArabic;
    return AlertDialog(
      title: Text(ar ? 'التحقق من وصول المبلغ' : 'Verify actual funds arrival'),
      content: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(widget.destination),
              const SizedBox(height: 12),
              Text(
                ar
                    ? 'افحص كشف حساب الشركة أو سجل محفظتها الفعلي. صورة العميل أو رمز QR لا يثبتان وصول المبلغ. هذا تحقق يدوي مسؤول وليس ربطاً مصرفياً آلياً.'
                    : 'Check the actual company bank or wallet statement. A customer screenshot or QR code is not proof of funds. This is a responsible manual review, not an automated bank integration.',
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _reference,
                maxLength: 160,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: ar
                      ? 'مرجع القيد الوارد في كشف الشركة'
                      : 'Incoming company statement reference',
                ),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _checked,
                onChanged: (v) => setState(() => _checked = v == true),
                title: Text(
                  ar
                      ? 'تحققت من المبلغ والعملة والحساب المستفيد في كشف الشركة، وليس من صورة العميل فقط.'
                      : 'I verified amount, currency and destination in the company statement, not only the customer image.',
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(ar ? 'إلغاء' : 'Cancel'),
        ),
        FilledButton(
          onPressed: !_checked || _reference.text.trim().length < 3
              ? null
              : () => Navigator.pop(context, _reference.text.trim()),
          child: Text(
            ar
                ? 'اعتماد وتسجيل السند المرتبط'
                : 'Approve and post linked receipt',
          ),
        ),
      ],
    );
  }
}

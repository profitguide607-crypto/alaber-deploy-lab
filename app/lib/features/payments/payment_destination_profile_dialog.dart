import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/widgets/image_reference_field.dart';
import 'payment_destination_profile.dart';

class PaymentDestinationProfileDialog extends StatefulWidget {
  const PaymentDestinationProfileDialog({
    super.key,
    required this.profile,
    required this.local,
    this.uploadImage,
  });
  final PaymentDestinationProfile profile;
  final bool local;
  final Future<String> Function(Uint8List bytes, String mime, String name)?
  uploadImage;
  @override
  State<PaymentDestinationProfileDialog> createState() => _ProfileDialogState();
}

class _ProfileDialogState extends State<PaymentDestinationProfileDialog> {
  final form = GlobalKey<FormState>();
  late final Map<String, TextEditingController> fields;
  late bool showProvider, showAccount, showInstructions;
  late bool requireSenderAccount, requireAttachment;
  @override
  void initState() {
    super.initState();
    final data = widget.profile.toJson();
    fields = {
      for (final key in [
        'displayName',
        'publicAccount',
        'accountHolder',
        'instructions',
        'iconUrl',
        'appUrl',
        'storeUrl',
        'referenceLabel',
        'qrImage',
      ])
        key: TextEditingController(text: '${data[key] ?? ''}'),
    };
    showProvider = widget.profile.showProvider;
    showAccount = widget.profile.showAccount;
    showInstructions = widget.profile.showInstructions;
    requireSenderAccount = widget.profile.requireSenderAccount;
    requireAttachment = widget.profile.requireAttachment;
  }

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Widget field(String key, String label, int max, {bool required = false}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: fields[key],
          maxLength: max,
          maxLines: key == 'instructions' ? 3 : 1,
          decoration: InputDecoration(
            labelText: label,
            hintText: label,
            counterText: '',
          ),
          validator: (v) =>
              required && (v?.trim().isEmpty ?? true) ? 'الحقل مطلوب' : null,
        ),
      );
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('بيانات الوجهة المعروضة للعميل'),
    content: SizedBox(
      width: 480,
      child: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              field('displayName', 'اسم البنك أو المحفظة', 120, required: true),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('إظهار اسم الجهة'),
                value: showProvider,
                onChanged: (v) => setState(() => showProvider = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('نشر حساب الشركة للتحويل'),
                value: showAccount,
                onChanged: (v) => setState(() => showAccount = v),
              ),
              if (showAccount) ...[
                field(
                  'publicAccount',
                  'رقم حساب الشركة المستفيد',
                  160,
                  required: true,
                ),
                field('accountHolder', 'اسم صاحب حساب الشركة', 160),
              ],
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('إظهار تعليمات التحويل'),
                value: showInstructions,
                onChanged: (v) => setState(() => showInstructions = v),
              ),
              if (showInstructions)
                field('instructions', 'تعليمات التحويل', 1000),
              field(
                'referenceLabel',
                'عنوان حقل مرجع التحويل الإلزامي',
                80,
                required: true,
              ),
              if (widget.local) ...[
                SwitchListTile(
                  title: const Text('إلزام حساب المرسل'),
                  value: requireSenderAccount,
                  onChanged: (v) => setState(() => requireSenderAccount = v),
                ),
                SwitchListTile(
                  title: const Text('إلزام صورة إشعار التحويل'),
                  value: requireAttachment,
                  onChanged: (v) => setState(() => requireAttachment = v),
                ),
                ImageReferenceField(
                  controller: fields['qrImage']!,
                  allowLocal: true,
                  label: 'صورة QR المعتمدة لحساب الشركة',
                ),
              ],
              field('appUrl', 'رابط فتح تطبيق الدفع', 500),
              field('storeUrl', 'رابط متجر التطبيقات', 500),
              ImageReferenceField(
                controller: fields['iconUrl']!,
                allowLocal: widget.local,
                uploadImage: widget.uploadImage,
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('إلغاء'),
      ),
      FilledButton(
        onPressed: () {
          if (!form.currentState!.validate()) return;
          Navigator.pop(
            context,
            PaymentDestinationProfile.fromJson({
              for (final e in fields.entries) e.key: e.value.text.trim(),
              'requireSenderAccount': requireSenderAccount,
              'requireAttachment': requireAttachment,
              'showProvider': showProvider,
              'showAccount': showAccount,
              'showInstructions': showInstructions,
              'revision': widget.profile.revision,
            }),
          );
        },
        child: const Text('حفظ'),
      ),
    ],
  );
}

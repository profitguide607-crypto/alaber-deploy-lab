import 'package:flutter/material.dart';

import '../domain/chat_engine_contract.dart';

const knowledgeLabels = <String, String>{
  'currency': 'عملة المتجر',
  'city': 'مدينة المتجر',
  'shippingInside': 'رسم الشحن داخل المدينة',
  'shippingOutside': 'رسم الشحن خارج المدينة',
  'deliveryInside': 'مدة التوصيل داخل المدينة',
  'deliveryOutside': 'مدة التوصيل خارج المدينة',
  'paymentMethods': 'طرق الدفع المنشورة — مفصولة بفواصل',
  'location': 'موقع المتجر',
  'hours': 'أوقات الدوام',
  'returnsPolicy': 'سياسة الاسترجاع',
  'appUrl': 'رابط التطبيق',
};
Future<void> editStoreKnowledge(
  BuildContext context,
  ChatEngineTransport transport,
) async {
  final data = Map<String, dynamic>.from(
    await transport.engine('knowledge') as Map,
  );
  if (!context.mounted) return;
  final controls = {
    for (final key in knowledgeLabels.keys)
      key: TextEditingController(
        text: data[key] is List
            ? (data[key] as List).join('، ')
            : '${data[key] ?? ''}',
      ),
  };
  try {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('معرفة المتجر المحلية'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'اترك القيمة الفارغة غير محددة. لا توجد عملة أو مدينة أو وسيلة دفع افتراضية مفترضة.',
                ),
                for (final key in knowledgeLabels.keys)
                  TextField(
                    controller: controls[key],
                    maxLength: 1000,
                    decoration: InputDecoration(
                      labelText: knowledgeLabels[key],
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final values = <String, dynamic>{
        for (final key in knowledgeLabels.keys) key: controls[key]!.text.trim(),
      };
      values['paymentMethods'] = controls['paymentMethods']!.text
          .split(RegExp('[,،]'))
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      await transport.engine('knowledge', method: 'PUT', data: values);
    }
  } finally {
    for (final controller in controls.values) {
      controller.dispose();
    }
  }
}

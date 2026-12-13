import 'package:flutter/material.dart';

Future<bool?> assistantPreferenceDialog(
  BuildContext context,
  bool initial,
) async {
  var enabled = initial;
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, update) => AlertDialog(
        title: const Text('تفضيلات هذه الجلسة فقط'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'لا حفظ على القرص ولا إرسال خارجي. نخزن فئات الأسئلة فقط لترتيب الاقتراحات، لا نصها أو بياناتك المالية. تنتهي خلال 15 دقيقة أو عند الإغلاق والحذف وتغير النطاق.',
              ),
              SwitchListTile(
                title: const Text('تخصيص الاقتراحات في هذه الجلسة'),
                value: enabled,
                onChanged: (v) => update(() => enabled = v),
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
            onPressed: () => Navigator.pop(ctx, enabled),
            child: const Text('تطبيق للجلسة'),
          ),
        ],
      ),
    ),
  );
  return result;
}

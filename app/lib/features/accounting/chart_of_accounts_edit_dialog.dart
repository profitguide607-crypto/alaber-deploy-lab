import 'package:flutter/material.dart';

Future<Map<String, dynamic>?> showEditAccountDialog(
  BuildContext context,
  Map<String, dynamic> account, {
  VoidCallback? onCurrencies,
}) async {
  final ar = TextEditingController(
    text: '${account['name_ar'] ?? account['nameAr'] ?? ''}',
  );
  final en = TextEditingController(
    text: '${account['name_en'] ?? account['nameEn'] ?? ''}',
  );
  var balance =
      '${account['normal_balance'] ?? account['normalBalance'] ?? 'debit'}';
  final form = GlobalKey<FormState>();
  final result = await showDialog<Map<String, dynamic>>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('تعديل الحساب'),
        content: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: ar,
                decoration: const InputDecoration(
                  labelText: 'اسم الحساب بالعربية',
                ),
                validator: _required,
              ),
              TextFormField(
                controller: en,
                decoration: const InputDecoration(
                  labelText: 'اسم الحساب بالإنجليزية',
                ),
                validator: _required,
              ),
              if (onCurrencies != null)
                OutlinedButton.icon(
                  onPressed: onCurrencies,
                  icon: const Icon(Icons.currency_exchange),
                  label: const Text('عملات الحساب نفسه'),
                ),
              DropdownButtonFormField<String>(
                initialValue: balance,
                decoration: const InputDecoration(labelText: 'الرصيد الطبيعي'),
                items: const [
                  DropdownMenuItem(value: 'debit', child: Text('مدين')),
                  DropdownMenuItem(value: 'credit', child: Text('دائن')),
                ],
                onChanged: (value) =>
                    setState(() => balance = value ?? balance),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              if (!form.currentState!.validate()) return;
              Navigator.pop(dialog, {
                'nameAr': ar.text.trim(),
                'nameEn': en.text.trim(),
                'normalBalance': balance,
              });
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    ),
  );
  ar.dispose();
  en.dispose();
  return result;
}

String? _required(String? value) =>
    value == null || value.trim().length < 2 ? 'هذا الحقل مطلوب' : null;

import 'package:flutter/material.dart';

import '../../core/widgets/awaited_metadata_dialog.dart';

Future<bool?> showSalesTaxRuleDialog(
  BuildContext context,
  List<Map<String, dynamic>> accounts, {
  required bool Function() isCurrent,
  required Future<void> Function(Map<String, dynamic>) onSave,
  VoidCallback? onFailure,
}) async {
  final form = GlobalKey<FormState>();
  final code = TextEditingController();
  final ar = TextEditingController();
  final en = TextEditingController();
  final rate = TextEditingController();
  final source = TextEditingController();
  String? account;
  String type = 'sales';
  String treatment = 'standard';
  String effective = DateTime.now().toUtc().toIso8601String().substring(0, 10);
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialog) => MetadataControllerScope(
      controllers: [code, ar, en, rate, source],
      child: StatefulBuilder(
        builder: (context, update) => AwaitedMetadataDialog(
          title: 'مسودة ضريبة مبيعات',
          formKey: form,
          isCurrent: isCurrent,
          onSave: onSave,
          onFailure: onFailure,
          saveLabel: 'حفظ مسودة فقط',
          prepare: () => {
            'code': code.text.trim(),
            'nameAr': ar.text.trim(),
            'nameEn': en.text.trim(),
            'taxType': type,
            'treatment': treatment,
            'scope': 'sales',
            'base': 'net',
            if (treatment == 'standard' || treatment == 'zero_rated')
              'rateBps': treatment == 'zero_rated' ? 0 : _bps(rate.text)!,
            'outputAccountId': account,
            'sourceReference': source.text.trim(),
            'effectiveFrom': effective,
            'approvalStatus': 'draft',
          },
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'لا نسبة افتراضية. الاعتماد خطوة منفصلة؛ عند تغيير النسبة أضف نسخة مؤرخة من الرمز نفسه، ولا تعدّل الفاتورة الأصلية.',
              ),
              TextFormField(
                controller: code,
                decoration: const InputDecoration(
                  labelText: 'رمز ثابت بالحروف الكبيرة',
                ),
                validator: (s) =>
                    RegExp(r'^[A-Z][A-Z0-9_.-]{1,40}$')
                        .hasMatch(s?.trim() ?? '')
                    ? null
                    : 'مثال صيغة: SALES_TAX',
              ),
              TextFormField(
                controller: ar,
                decoration: const InputDecoration(labelText: 'الاسم العربي'),
                validator: _required,
              ),
              TextFormField(
                controller: en,
                decoration: const InputDecoration(labelText: 'الاسم الإنجليزي'),
                validator: _required,
              ),
              DropdownButtonFormField<String>(
                initialValue: type,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'نوع ضريبة المبيعات',
                ),
                items: const [
                  DropdownMenuItem(value: 'sales', child: Text('ضريبة مبيعات')),
                  DropdownMenuItem(
                    value: 'vat',
                    child: Text('قيمة مضافة على المبيعات'),
                  ),
                  DropdownMenuItem(
                    value: 'gst',
                    child: Text('ضريبة سلع وخدمات على المبيعات'),
                  ),
                ],
                onChanged: (v) => update(() => type = v!),
              ),
              DropdownButtonFormField<String>(
                initialValue: treatment,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'المعاملة'),
                items: const [
                  DropdownMenuItem(
                    value: 'standard',
                    child: Text('نسبة محددة'),
                  ),
                  DropdownMenuItem(value: 'zero_rated', child: Text('صفرية')),
                  DropdownMenuItem(value: 'exempt', child: Text('معفاة')),
                  DropdownMenuItem(
                    value: 'out_of_scope',
                    child: Text('خارج النطاق'),
                  ),
                ],
                onChanged: (v) => update(() => treatment = v!),
              ),
              if (treatment == 'standard')
                TextFormField(
                  controller: rate,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'النسبة المئوية — حتى منزلتين عشريتين',
                  ),
                  validator: (s) => _bps(s ?? '') == null
                      ? 'أدخل نسبة من 0 إلى 100 بلا تقريب'
                      : null,
                ),
              DropdownButtonFormField<String>(
                initialValue: account,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'حساب التزام ضريبة المبيعات',
                ),
                items: accounts
                    .where(
                      (a) =>
                          a['account_type'] == 'liability' &&
                          (a['is_posting'] == true || a['is_posting'] == 1) &&
                          a['is_active'] != 0 &&
                          a['is_active'] != false,
                    )
                    .map(
                      (a) => DropdownMenuItem(
                        value: a['id'].toString(),
                        child: Text(
                          '${a['code']} · ${a['name_ar']}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) => update(() => account = v),
                validator: (s) =>
                    s == null ? 'اختر حساباً قائماً؛ لا ينشأ حساب مكرر' : null,
              ),
              TextFormField(
                controller: source,
                decoration: const InputDecoration(
                  labelText: 'مرجع قرار النسبة/المصدر النظامي',
                ),
                validator: (s) =>
                    (s?.trim().length ?? 0) < 2 || (s?.trim().length ?? 0) > 500
                    ? 'مرجع مطلوب حتى 500 حرف'
                    : null,
                maxLength: 500,
              ),
              ListTile(
                title: const Text('تاريخ السريان'),
                subtitle: Text(effective),
                trailing: const Icon(Icons.event),
                onTap: () async {
                  final today = DateTime.now();
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: DateTime.parse(effective),
                    firstDate: DateTime(today.year, today.month, today.day),
                    lastDate: DateTime(2199),
                  );
                  if (context.mounted && picked != null) {
                    update(
                      () =>
                          effective = picked.toIso8601String().substring(0, 10),
                    );
                  }
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
  return result;
}

String? _required(String? s) =>
    (s?.trim().length ?? 0) < 2 || (s?.trim().length ?? 0) > 120
    ? 'أدخل نصًا من 2 إلى 120 حرفًا'
    : null;
int? _bps(String text) {
  final s = text.trim();
  if (!RegExp(r'^\d{1,3}(\.\d{1,2})?$').hasMatch(s)) return null;
  final parts = s.split('.');
  final n =
      int.parse(parts[0]) * 100 +
      (parts.length == 1 ? 0 : int.parse(parts[1].padRight(2, '0')));
  return n > 10000 ? null : n;
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/financial_numbers.dart';
import 'local_partner_service.dart';

Future<bool?> showLocalPartnerEditor(
  BuildContext context,
  WidgetRef ref,
  String company,
  String kind,
  Map<String, dynamic>? row,
) async {
  final service = ref.read(localPartnerServiceProvider);
  final carrier = kind == 'carrier';
  final fields = <String, TextEditingController>{
    for (final key in [
      'name',
      'phone',
      'area',
      'route',
      'reference',
      'catalog_sku',
      'notes',
    ])
      key: TextEditingController(text: '${row?[key] ?? ''}'),
  };
  final liabilities = carrier
      ? service.accounts(company, 'liability')
      : <Map<String, dynamic>>[];
  final expenses = carrier
      ? service.accounts(company, 'expense')
      : <Map<String, dynamic>>[];
  final currencies =
      service.store
          .list('currency')
          .where((r) => r['is_active'] != 0 && r['is_active'] != false)
          .map((r) => '${r['code'] ?? r['id']}')
          .toSet()
          .toList()
        ..sort();
  String? currency = currencies.contains(row?['currency'])
      ? row!['currency'] as String
      : currencies
                .where(
                  (c) =>
                      c ==
                      service.store.get(
                        'company',
                        company,
                      )?['functional_currency'],
                )
                .firstOrNull ??
            currencies.firstOrNull;
  int digits() =>
      (service.store
                  .list('currency')
                  .where((r) => (r['code'] ?? r['id']) == currency)
                  .firstOrNull?['minor_unit']
              as num?)
          ?.toInt() ??
      0;
  String? ledger = liabilities.any((r) => r['id'] == row?['ledger_id'])
      ? row!['ledger_id'] as String
      : null;
  String? expense = expenses.any((r) => r['id'] == row?['expense_id'])
      ? row!['expense_id'] as String
      : expenses.where((r) => r['role'] == 'opex_shipping').firstOrNull?['id']
            as String?;
  String basis = '${row?['basis'] ?? 'fixed'}';
  final flat = TextEditingController(
    text: FinancialNumbers.formatMinor(
      row?['flat_minor'] as int? ?? 0,
      digits(),
    ),
  );
  final rate = TextEditingController(
    text: FinancialNumbers.formatMinor(row?['rate_bps'] as int? ?? 0, 2),
  );
  bool saving = false;
  String? error;
  try {
    return await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialog) => StatefulBuilder(
        builder: (ctx, update) {
          Widget text(String key, String label, {int lines = 1}) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextField(
              controller: fields[key],
              enabled: !saving,
              maxLines: lines,
              maxLength: key == 'notes'
                  ? 1000
                  : key == 'name'
                  ? 160
                  : 200,
              decoration: InputDecoration(labelText: label, counterText: ''),
            ),
          );
          Widget account(
            String title,
            List<Map<String, dynamic>> options,
            String? value,
            void Function(String?) change,
          ) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: DropdownButtonFormField<String>(
              initialValue: value,
              isExpanded: true,
              decoration: InputDecoration(labelText: title),
              items: [
                for (final r in options)
                  DropdownMenuItem(
                    value: '${r['id']}',
                    child: Text(
                      '${r['code']} · ${r['name_ar']}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: saving ? null : change,
            ),
          );
          return AlertDialog(
            title: Text(
              carrier ? 'شركة شحن وتوصيل محلية' : 'شريك / مصدر توريد محلي',
            ),
            content: SizedBox(
              width: 500,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    text('name', 'الاسم'),
                    text('phone', 'التواصل (اختياري)'),
                    text('area', 'نطاق الخدمة / المنطقة (اختياري)'),
                    text('route', 'المسار المحلي (اختياري)'),
                    text('reference', 'مرجع الربط الخارجي (اختياري)'),
                    if (!carrier)
                      text('catalog_sku', 'رمز صنف الكتالوج المرتبط (اختياري)'),
                    if (carrier) ...[
                      account(
                        'حساب مستحقات شركة التوصيل',
                        liabilities,
                        ledger,
                        (v) => update(() => ledger = v),
                      ),
                      account(
                        'حساب مصروف خدمة التوصيل',
                        expenses,
                        expense,
                        (v) => update(() => expense = v),
                      ),
                      DropdownButtonFormField<String>(
                        initialValue: currency,
                        decoration: const InputDecoration(
                          labelText: 'عملة الاتفاق',
                        ),
                        items: [
                          for (final c in currencies)
                            DropdownMenuItem(value: c, child: Text(c)),
                        ],
                        onChanged: saving
                            ? null
                            : (v) => update(() {
                                currency = v;
                                flat.text = '0';
                              }),
                      ),
                      DropdownButtonFormField<String>(
                        initialValue: basis,
                        decoration: const InputDecoration(
                          labelText: 'أساس احتساب العمولة',
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'fixed',
                            child: Text('مبلغ ثابت فقط'),
                          ),
                          DropdownMenuItem(
                            value: 'products',
                            child: Text('نسبة من صافي المنتجات دون الضريبة'),
                          ),
                          DropdownMenuItem(
                            value: 'delivery',
                            child: Text('نسبة من صافي رسم التوصيل'),
                          ),
                        ],
                        onChanged: saving
                            ? null
                            : (v) => update(() {
                                basis = v!;
                                if (basis == 'fixed') rate.text = '0';
                              }),
                      ),
                      TextField(
                        controller: flat,
                        enabled: !saving,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText:
                              'مبلغ ثابت بعملة الاتفاق (صفر إذا لا يوجد)',
                        ),
                      ),
                      if (basis != 'fixed')
                        TextField(
                          controller: rate,
                          enabled: !saving,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'النسبة % — حتى منزلتين عشريتين',
                          ),
                        ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'الاستحقاق عند تأكيد الاستلام المحلي، وليس عند حفظ الشركة. لا دفع نقدي تلقائي. الخدمة المكتملة لا تعكس عمولتها تلقائيًا عند إرجاع البضاعة. المبلغ الثابت يضاف إلى النسبة إن حُددا معًا. تعديل الاتفاق يسري على التعيينات الجديدة فقط.',
                        ),
                      ),
                    ],
                    text(
                      'notes',
                      'ملاحظات الاتفاق / المصدر (اختياري)',
                      lines: 3,
                    ),
                    if (error != null)
                      Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(ctx).colorScheme.error,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(dialog, false),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        update(() {
                          saving = true;
                          error = null;
                        });
                        try {
                          await service.save(company, kind, {
                            '_revision': row?['revision'],
                            for (final entry in fields.entries)
                              entry.key: entry.value.text,
                            if (carrier) ...{
                              'ledger_id': ledger,
                              'expense_id': expense,
                              'currency': currency,
                              'basis': basis,
                              'flat_minor': FinancialNumbers.parseMinor(
                                flat.text,
                                digits(),
                              ),
                              'rate_bps': basis == 'fixed'
                                  ? 0
                                  : FinancialNumbers.parseMinor(rate.text, 2),
                            },
                          }, id: row?['id'] as String?);
                          if (dialog.mounted) Navigator.pop(dialog, true);
                        } catch (_) {
                          if (ctx.mounted) {
                            update(() {
                              saving = false;
                              error = 'لم يُحفظ: راجع الاسم والحسابات والعملات والمبالغ والصلاحيات الحالية.';
                            });
                          }
                        }
                      },
                child: Text(saving ? 'جارٍ الحفظ' : 'حفظ'),
              ),
            ],
          );
        },
      ),
    );
  } finally {
    // Route animations may still hold fields for a frame after the dialog exits.
    await Future<void>.delayed(const Duration(milliseconds: 350));
    for (final c in fields.values) {
      c.dispose();
    }
    flat.dispose();
    rate.dispose();
  }
}

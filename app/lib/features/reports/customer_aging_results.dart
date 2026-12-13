import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';
import '../catalog/catalog_repository.dart';

class CustomerAgingResults extends StatelessWidget {
  const CustomerAgingResults({
    required this.data,
    required this.unit,
    super.key,
  });
  final Map<String, dynamic> data;
  final CurrencyUnit? unit;

  @override
  Widget build(BuildContext context) {
    final ar = context.strings.isArabic;
    final rows = (data['rows'] as List).cast<Map>();
    final totals = data['totals'] as Map;
    String money(Object? value) => value is int && unit != null
        ? unit!.format(value)
        : (ar ? 'بيانات العملة غير مكتملة' : 'Currency data unavailable');
    final labels = {
      'age0to30Minor': ar ? '0–30 يومًا' : '0–30 days',
      'age31to60Minor': ar ? '31–60 يومًا' : '31–60 days',
      'age61to90Minor': ar ? '61–90 يومًا' : '61–90 days',
      'age91plusMinor': ar ? '91 يومًا فأكثر' : '91+ days',
      'receivableMinor': ar ? 'رصيد مدين' : 'Debit balance',
      'customerCreditMinor': ar ? 'رصيد دائن للعميل' : 'Customer credit',
      'ledgerClosingMinor': ar ? 'صافي رصيد الدفتر' : 'Net ledger balance',
    };
    Widget amounts(Map row) => Wrap(
      spacing: 18,
      runSpacing: 8,
      children: [
        for (final entry in labels.entries)
          Text('${entry.value}: ${money(row[entry.key])}'),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          ar
              ? 'أعمار الرصيد حتى ${data['asOf']} — ${data['currency']}'
              : 'Balance aging as of ${data['asOf']} — ${data['currency']}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text(
          ar
              ? 'العمر محسوب من تاريخ القيد، وليس تاريخ الاستحقاق. توزيع الأرصدة الدائنة بالأقدم أولًا لغرض العرض فقط؛ لا ينشئ تخصيص سداد أو استردادًا.'
              : 'Age uses posting dates, not due dates. Credits use reporting-only FIFO; no actual payment allocation or refund is created.',
        ),
        for (final row in rows)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${row[ar ? 'nameAr' : 'nameEn']} · ${row['customerId']}',
                  ),
                  amounts(row),
                ],
              ),
            ),
          ),
        if (rows.isEmpty)
          Text(ar ? 'لا يوجد عملاء ضمن النطاق' : 'No customers in scope'),
        const Divider(),
        Text(ar ? 'الإجمالي — بعملة واحدة' : 'Totals — single currency'),
        amounts(totals),
      ],
    );
  }
}

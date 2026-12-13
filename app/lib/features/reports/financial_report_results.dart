import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';
import '../catalog/catalog_repository.dart';
import 'customer_aging_results.dart';

class FinancialReportResults extends StatelessWidget {
  const FinancialReportResults({
    required this.data,
    required this.kind,
    required this.currencyCode,
    required this.currencyUnit,
    super.key,
  });
  final Map<String, dynamic> data;
  final String kind;
  final String currencyCode;
  final CurrencyUnit? currencyUnit;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    if (kind == 'customer-aging') {
      return CustomerAgingResults(data: data, unit: currencyUnit);
    }
    final rows = (data['rows'] as List? ?? const [])
        .whereType<Map>()
        .map((row) => row.cast<String, dynamic>())
        .toList();
    final totals =
        (data['totals'] as Map?)?.cast<String, dynamic>() ??
        const <String, dynamic>{};
    final rates = (data['exchangeRates'] as List? ?? const [])
        .whereType<Map>()
        .toList();
    final companies = (data['companies'] as List? ?? const [])
        .whereType<Map>()
        .toList();
    String amount(num? value) =>
        currencyUnit?.format(value?.toInt() ?? 0) ??
        (s.isArabic ? 'بيانات العملة غير مكتملة' : 'Currency data unavailable');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (data['dataFreshness'] == 'cached_offline')
          Text(
            s.isArabic ? 'نسخة مخبأة دون اتصال؛ ليست مطابقة حديثة مع السيرفر.' : 'Offline cached snapshot; not a current server reconciliation.',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (companies.isNotEmpty) ...[
          Text(s.functionalCurrency),
          for (final company in companies)
            Text(
              '${company['companyCode']}: ${company['functionalCurrency'] ?? ''}',
            ),
        ],
        if (rates.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(s.exchangeRates, style: Theme.of(context).textTheme.titleSmall),
          for (final rate in rates)
            Text(
              '${rate['companyId']} · ${rate['currency']}: ${rate['numerator']}/${rate['denominator']} · ${rate['effectiveAt']}',
            ),
        ],
        if (kind == 'sales-tax' && data['hasActivity'] == false)
          Text(
            s.isArabic
                ? 'لا توجد قيود ضريبة في الفترة؛ هذه ليست شهادة قبول دورة أعمال.'
                : 'No tax ledger activity in the period; this is not business-cycle acceptance.',
          ),
        if (data['translationBasis'] != null)
          Text(
            '${s.translationBasis}: ${_basisLabel(data['translationBasis'], s)}',
          ),
        const SizedBox(height: 8),
        for (final row in rows)
          Card(
            child: ListTile(
              title: Text(
                '${(s.isArabic ? row['nameAr'] : row['nameEn']) ?? row['code'] ?? ''} · ${row['code'] ?? ''}',
              ),
              subtitle: kind == 'trial-balance'
                  ? Padding(
                      padding: const EdgeInsets.only(top: 10, bottom: 6),
                      child: Wrap(
                        spacing: 24,
                        runSpacing: 8,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.debit,
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                              Text(
                                amount(row['debitMinor'] as num?),
                                textDirection: TextDirection.ltr,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.credit,
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                              Text(
                                amount(row['creditMinor'] as num?),
                                textDirection: TextDirection.ltr,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                            ],
                          ),
                        ],
                      ),
                    )
                  : Text(_rowSubtitle(row, amount, s)),
            ),
          ),
        if (rows.isEmpty) Text(s.empty),
        const Divider(),
        for (final entry in totals.entries)
          if (entry.value is num || entry.value is bool)
            ListTile(
              dense: true,
              title: Text(_totalLabel(entry.key, s)),
              trailing: Text(
                entry.value is bool
                    ? (entry.value == true ? s.yes : s.no)
                    : entry.key.endsWith('Entries')
                    ? '${entry.value}'
                    : amount(entry.value as num),
              ),
            ),
        Text(
          s.reportTranslationWarning,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  String _rowSubtitle(
    Map<String, dynamic> row,
    String Function(num?) amount,
    AppStrings s,
  ) {
    if (kind == 'sales-tax') {
      final label = s.isArabic;
      final status = row['reconciled'] == true
          ? (label ? 'مطابق' : 'Reconciled')
          : (label
                ? 'يتطلب مراجعة — غير معتمد'
                : 'Review required — not accepted');
      return '${row['documentType']} · ${row['occurredAt']}\n'
          '${label ? 'القيد' : 'Journal'}: ${row['entryId']}\n'
          '${label ? 'صافي البيع' : 'Net sales'}: ${amount(row['netSalesMinor'] as num?)} · '
          '${label ? 'الخصم' : 'Discount'}: ${amount(row['discountMinor'] as num?)}\n'
          '${label ? 'ضريبة المستند' : 'Document tax'}: ${amount(row['expectedTaxMinor'] as num?)} · '
          '${label ? 'ضريبة الدفتر' : 'Ledger tax'}: ${amount(row['ledgerTaxMinor'] as num?)}\n'
          '${label ? 'الفرق' : 'Difference'}: ${amount(row['reconciliationDifferenceMinor'] as num?)} · $status';
    }
    if (kind == 'trial-balance') {
      return '${s.debit}: ${amount(row['debitMinor'] as num?)} · ${s.credit}: ${amount(row['creditMinor'] as num?)}';
    }
    final value = kind == 'profit-and-loss'
        ? row['amountMinor']
        : row['balanceMinor'];
    return amount(value as num?);
  }

  String _totalLabel(String key, AppStrings s) => switch (key) {
    'debitMinor' => s.debit,
    'creditMinor' => s.credit,
    'revenueMinor' => s.revenue,
    'expenseMinor' => s.expenses,
    'netIncomeMinor' => s.netIncome,
    'assetsMinor' => s.assets,
    'liabilitiesMinor' => s.liabilities,
    'equityMinor' => s.equity,
    'translationAdjustmentMinor' => s.translationAdjustment,
    'liabilitiesAndEquityMinor' => s.liabilitiesAndEquity,
    'netSalesMinor' =>
      s.isArabic ? 'صافي المبيعات بعد المرتجعات' : 'Net sales after returns',
    'discountMinor' =>
      s.isArabic
          ? 'خصم المبيعات (قبل عكس المرتجعات)'
          : 'Sales discount (before return reversals)',
    'expectedTaxMinor' =>
      s.isArabic ? 'الضريبة حسب المستندات' : 'Tax per documents',
    'ledgerTaxMinor' => s.isArabic ? 'الضريبة حسب الدفتر' : 'Tax per ledger',
    'reconciliationDifferenceMinor' =>
      s.isArabic ? 'فرق المطابقة' : 'Reconciliation difference',
    'unclassifiedEntries' =>
      s.isArabic ? 'عدد القيود غير المصنفة' : 'Unclassified entries',
    'reviewRequiredEntries' =>
      s.isArabic ? 'عدد القيود التي تتطلب مراجعة' : 'Entries requiring review',
    'reconciled' =>
      s.isArabic ? 'المستندات مطابقة للدفتر' : 'Documents match ledger',
    'balanced' => s.balanced,
    _ => key,
  };

  String _basisLabel(Object basis, AppStrings s) {
    String label(Object? value) => switch (value) {
      'transaction_timestamp' => s.transactionTimestamp,
      'period_end_rate' => s.periodEndRate,
      _ => value.toString(),
    };
    if (basis is Map) {
      return basis.entries
          .map((entry) => '${entry.key}: ${label(entry.value)}')
          .join(' · ');
    }
    return label(basis);
  }
}

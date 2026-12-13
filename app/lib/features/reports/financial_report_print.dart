import 'package:flutter/services.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/printing/reference_print_style.dart';
import '../catalog/catalog_money.dart';

/// Human-facing PDF projection of the existing displayed snapshot. CSV/XLSX/JSON
/// remain lossless technical exports. No sums, FX conversion or fresh-data claim.
abstract final class FinancialReportPrint {
  static const titles = {
    'trial-balance': 'ميزان المراجعة',
    'profit-and-loss': 'الأرباح والخسائر',
    'balance-sheet': 'الميزانية العمومية',
    'customer-aging': 'أعمار أرصدة العملاء',
    'sales-tax': 'تقرير ضريبة المبيعات',
  };
  static const labels = {
    'code': 'رمز الحساب',
    'nameAr': 'الاسم',
    'nameEn': 'الاسم بالإنجليزية',
    'companyId': 'معرّف الشركة',
    'company_id': 'معرّف الشركة',
    'debitMinor': 'مدين',
    'creditMinor': 'دائن',
    'amountMinor': 'القيمة',
    'balanceMinor': 'الرصيد',
    'totalMinor': 'الإجمالي',
    'debit': 'مدين',
    'credit': 'دائن',
    'assetsMinor': 'الأصول',
    'liabilitiesMinor': 'الخصوم',
    'equityMinor': 'حقوق الملكية',
    'revenueMinor': 'الإيرادات',
    'expenseMinor': 'المصروفات',
    'profitMinor': 'صافي الربح',
    'differenceMinor': 'الفرق',
    'customerId': 'معرّف العميل',
    'customerName': 'اسم العميل',
    'currency': 'العملة',
    'from': 'من تاريخ',
    'to': 'إلى تاريخ',
    'asOf': 'حتى تاريخ',
    'costCenterId': 'مركز التكلفة',
    'count': 'العدد',
    'invoiceCount': 'عدد الفواتير',
    'source': 'مصدر البيانات',
    'dataFreshness': 'حالة البيانات',
    'freshness': 'حالة البيانات',
    'balanced': 'متوازن',
    'totalDebitMinor': 'إجمالي المدين',
    'totalCreditMinor': 'إجمالي الدائن',
    'netProfitMinor': 'صافي الربح',
    'netIncomeMinor': 'صافي الدخل',
    'taxMinor': 'الضريبة',
    'taxableMinor': 'القيمة الخاضعة',
    'taxTotalMinor': 'إجمالي الضريبة',
    'netMinor': 'الصافي',
    'period': 'الفترة',
    'date': 'التاريخ',
    'status': 'الحالة',
  };
  static String label(String key) =>
      labels[key] ??
      key
          .replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}')
          .replaceAll('_', ' ');

  static String scalar(String key, Object? value, String currency) {
    if (value == null || value == '') return '—';
    if (value is bool) return value ? 'نعم' : 'لا';
    if ((key.endsWith('Minor') || key.endsWith('_minor')) && value is int) {
      return CatalogMoney(value, currency).format();
    }
    return switch ('$value') {
      'local_current_snapshot' => 'نسخة محلية من البيانات المعروضة',
      'unverified' => 'لم تُؤكد حداثة البيانات',
      'local' => 'محلي',
      'remote' => 'السيرفر',
      _ => '$value',
    };
  }

  static Iterable<(String, String)> fields(
    Map source,
    String currency, {
    String prefix = '',
  }) sync* {
    for (final entry in source.entries) {
      final key = '${entry.key}', name = '$prefix${label('${entry.key}')}';
      final value = entry.value;
      if (value is Map) {
        if (value.isEmpty) yield (name, '—');
        yield* fields(value, currency, prefix: '$name — ');
      } else if (value is List) {
        for (var i = 0; i < value.length; i++) {
          if (value[i] is Map) {
            yield* fields(
              value[i] as Map,
              currency,
              prefix: '$name ${i + 1} — ',
            );
          } else {
            yield ('$name ${i + 1}', scalar(key, value[i], currency));
          }
        }
        if (value.isEmpty) yield (name, '—');
      } else {
        yield (name, scalar(key, value, currency));
      }
    }
  }

  static Future<Uint8List> encode(Map<String, dynamic> snapshot) async {
    final report = snapshot['report'] as Map, scope = snapshot['scope'] as Map;
    final currency = '${scope['currency']}';
    final title = titles['${scope['kind']}'] ?? 'تقرير مالي';
    final metadata = <String, dynamic>{
      'currency': currency,
      if (scope['kind'] == 'balance-sheet' || scope['kind'] == 'customer-aging')
        'asOf': scope['asOf']
      else ...{
        'from': scope['from'],
        'to': scope['to'],
      },
      'الشركات':
          scope['companyNames'] is List &&
              (scope['companyNames'] as List).isNotEmpty
          ? scope['companyNames']
          : scope['companies'],
      if (scope['costCenterId'] != null) 'costCenterId': scope['costCenterId'],
      if (scope['customerId'] != null) 'customerId': scope['customerId'],
      for (final e in report.entries)
        if (![
          'rows',
          'totals',
          'currency',
          'from',
          'to',
          'asOf',
        ].contains(e.key))
          '${e.key}': e.value,
    };
    final doc = pw.Document(
      title: title,
      theme: await ReferencePrintStyle.theme(),
    );
    doc.addPage(
      pw.MultiPage(
        pageFormat: ReferencePrintStyle.reportPageFormat,
        maxPages: 1000,
        margin: ReferencePrintStyle.margin,
        textDirection: pw.TextDirection.rtl,
        header: (context) => context.pageNumber == 1
            ? pw.SizedBox()
            : pw.Text(title, style: ReferencePrintStyle.text(size: 10)),
        footer: (context) =>
            ReferencePrintStyle.footer(context, identity: title),
        build: (_) => [
          ReferencePrintStyle.heading(title),
          ReferencePrintStyle.amount(currency, caption: 'عملة التقرير'),
          for (final entry in fields(metadata, currency))
            ...ReferencePrintStyle.fieldBlocks(entry.$1, entry.$2),
          ReferencePrintStyle.section('تفاصيل التقرير'),
          if ((report['rows'] as List).isEmpty)
            ReferencePrintStyle.notice('لا توجد بيانات ضمن النطاق المحدد.'),
          for (var i = 0; i < (report['rows'] as List).length; i++) ...[
            ReferencePrintStyle.section('السجل ${i + 1}'),
            for (final entry in fields(
              (report['rows'] as List)[i] as Map,
              currency,
            ))
              ...ReferencePrintStyle.fieldBlocks(entry.$1, entry.$2),
          ],
          ReferencePrintStyle.section('الإجماليات'),
          for (final entry in fields(report['totals'] as Map, currency))
            ...ReferencePrintStyle.fieldBlocks(
              entry.$1,
              entry.$2,
              prominent: true,
            ),
          ReferencePrintStyle.notice(
            'نسخة من البيانات المعروضة وقت التصدير. '
            'القيم المالية بحسب العملة الموضحة؛ لا تحويل أو دمج لعملات مختلفة.',
          ),
        ],
      ),
    );
    return doc.save();
  }
}

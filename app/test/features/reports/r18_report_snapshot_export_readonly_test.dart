import 'dart:convert';

import 'package:app/features/reports/financial_report_export.dart';
import 'package:excel_plus/excel_plus.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Map<String, dynamic> report() => {
    'currency': 'YER',
    'dataFreshness': 'local_current_snapshot',
    'rows': [
      {'code': '=CMD()', 'nameAr': 'حساب', 'balanceMinor': -25},
    ],
    'totals': {'balanceMinor': -25},
  };
  final scope = {
    'companies': ['c'],
    'currency': 'YER',
    'asOf': '2026-01-01',
  };
  test('snapshot is detached and retains scope, units and freshness', () {
    final raw = report();
    final frozen = FinancialReportExport.snapshot(raw, scope);
    (raw['totals'] as Map)['balanceMinor'] = 99;
    expect((frozen['report'] as Map)['totals']['balanceMinor'], -25);
    expect(frozen['freshness'], 'local_current_snapshot');
    expect(frozen['business_acceptance'], false);
    expect((frozen['scope'] as Map)['currency'], 'YER');
  });
  test('currency mismatch and unsafe minor-unit amounts are rejected', () {
    expect(
      () => FinancialReportExport.snapshot(report(), {
        ...scope,
        'currency': 'USD',
      }),
      throwsStateError,
    );
    expect(
      () => FinancialReportExport.snapshot({
        ...report(),
        'totals': {'balanceMinor': 9007199254740992},
      }, scope),
      throwsStateError,
    );
    expect(
      () => FinancialReportExport.snapshot({
        ...report(),
        'totals': {'balanceMinor': 1.5},
      }, scope),
      throwsStateError,
    );
  });
  test(
    'CSV neutralizes user formulas but preserves numeric negatives',
    () async {
      expect(FinancialReportExport.csvCell(' =SUM(1)'), '"\' =SUM(1)"');
      expect(FinancialReportExport.csvCell(-25), '"-25"');
      final bytes = await FinancialReportExport.encode(
        FinancialExportFormat.csv,
        FinancialReportExport.snapshot(report(), scope),
      );
      final text = utf8.decode(bytes);
      expect(bytes.take(3).toList(), [0xEF, 0xBB, 0xBF]);
      expect(text, contains("'=CMD()"));
      expect(text, contains('"-25"'));
    },
  );
  test(
    'JSON preserves original data rather than spreadsheet escaping',
    () async {
      final bytes = await FinancialReportExport.encode(
        FinancialExportFormat.json,
        FinancialReportExport.snapshot(report(), scope),
      );
      final value = jsonDecode(utf8.decode(bytes));
      expect(value['report']['rows'][0]['code'], '=CMD()');
      expect(value['report']['totals']['balanceMinor'], -25);
    },
  );
  test(
    'XLSX uses text cells for user formulas and integer cells for money',
    () async {
      final bytes = await FinancialReportExport.encode(
        FinancialExportFormat.xlsx,
        FinancialReportExport.snapshot(report(), scope),
      );
      final book = await Excel.decodeBytesAsync(bytes);
      final cells = book.tables.values.first.rows
          .expand((r) => r)
          .whereType<Data>()
          .toList();
      expect(
        cells.any(
          (c) =>
              c.value is TextCellValue &&
              (c.value as TextCellValue).value.toString() == '=CMD()',
        ),
        true,
      );
      expect(
        cells.any(
          (c) =>
              c.value is IntCellValue && (c.value as IntCellValue).value == -25,
        ),
        true,
      );
    },
  );
  test('PDF encodes with bundled Arabic fonts and a PDF signature', () async {
    final bytes = await FinancialReportExport.encode(
      FinancialExportFormat.pdf,
      FinancialReportExport.snapshot(report(), scope),
    );
    expect(ascii.decode(bytes.take(5).toList()), '%PDF-');
    expect(bytes.length, greaterThan(10000));
  });
}

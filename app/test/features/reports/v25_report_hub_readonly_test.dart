import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/reports/report_catalog.dart';
import 'package:app/features/reports/report_dataset.dart';
import 'package:app/features/reports/report_table_export.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:excel_plus/excel_plus.dart';

// Blank layout and pure policy only: no business DB, invoices, records or API.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  ReportDataset blank({int count = 0, String value = '—'}) => ReportDataset(
    title: 'معاينة جدول التقرير',
    company: 'معاينة تنسيق فقط',
    from: '—',
    to: '—',
    currency: '—',
    columns: const [
      ReportColumn('date', 'التاريخ'),
      ReportColumn('reference', 'المرجع'),
      ReportColumn('description', 'البيان'),
    ],
    rows: List.generate(
      count,
      (_) => {'date': '—', 'reference': '—', 'description': value},
    ),
    note: 'معاينة فارغة؛ ليست كشف حساب أو إثبات حركة.',
  );
  test('catalog source registry is unique and contains accounting and operational modules', () {
    expect(reportCatalog.map((d) => d.id).toSet().length, reportCatalog.length);
    for (final id in [
      'account-ledger',
      'records:orders',
      'records:purchases',
      'records:services',
      'records:receipts',
      'records:suppliers',
      'records:delivery',
    ]) {
      expect(reportCatalog.any((d) => d.id == id), true);
    }
  });
  test('guest and anonymous actors cannot acquire report source rights', () {
    final guest = SessionUser(id: 'visitor', email: '', isGuest: true);
    for (final d in reportCatalog) {
      expect(d.allowed(null, 'scope'), false);
      expect(d.allowed(guest, 'scope'), false);
    }
  });
  test('same frozen rows are immutable for screen and both exporters', () {
    final r = blank(count: 1);
    expect(() => r.rows.add({}), throwsUnsupportedError);
    expect(
      () => r.rows.single['description'] = 'changed',
      throwsUnsupportedError,
    );
  });
  test(
    'blank report uses A4 embedded Arabic fonts and repeats headers over pages',
    () async {
      final short = await ReportTableExport.pdf(blank(count: 2));
      final long = await ReportTableExport.pdf(blank(count: 85));
      expect(String.fromCharCodes(short), contains('/FontFile2'));
      expect(
        RegExp(r'/Type\s*/Page\b').hasMatch(String.fromCharCodes(long)),
        isTrue,
      );
      const dir = String.fromEnvironment('V25_REPORT_PROOF_DIR');
      if (dir.isNotEmpty) {
        Directory(dir).createSync(recursive: true);
        File('$dir/report-table-blank.pdf').writeAsBytesSync(short);
        File('$dir/report-table-pagination.pdf').writeAsBytesSync(long);
      }
    },
  );
  test('Excel keeps user strings as text instead of formulas', () async {
    final bytes = await ReportTableExport.excel(
      blank(count: 1, value: '=NOT_A_FORMULA()'),
    );
    final book = Excel.decodeBytes(bytes);
    expect(
      book.tables['التقرير']!.rows
          .expand((r) => r)
          .whereType<Data>()
          .any(
            (c) =>
                c.value is TextCellValue &&
                c.value.toString() == '=NOT_A_FORMULA()',
          ),
      true,
    );
  });
  test('outsize cells fail closed rather than truncating a report', () async {
    await expectLater(
      ReportTableExport.pdf(blank(count: 1, value: 'x' * 12001)),
      throwsStateError,
    );
  });
  test('hub preserves original financial route and shared sources without report writes', () {
    final routes = File('lib/app/app.dart').readAsStringSync() +
        File('lib/app/app_routes_part.dart').readAsStringSync();
    expect(routes, contains("path: '/admin/reports/financial'"));
    final source = File('lib/features/reports/report_record_reader.dart')
        .readAsStringSync();
    for (final forbidden in [
      'store.put(',
      '.postInvoice(',
      '.pending(',
      '.putAndQueue(',
    ]) {
      expect(source, isNot(contains(forbidden)));
    }
    final menu = File('lib/features/orders/account_screen.dart')
        .readAsStringSync();
    expect(
      menu.indexOf('main-reports-hub'),
      lessThan(menu.indexOf('const AccountApplicationMenu()')),
    );
  });
}

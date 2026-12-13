import 'dart:typed_data';

import 'package:excel_plus/excel_plus.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/printing/reference_print_style.dart';
import 'report_dataset.dart';

/// Single immutable table feeds screen/PDF/XLSX. No queries during export.
abstract final class ReportTableExport {
  static Future<Uint8List> pdf(ReportDataset report) async {
    _validate(report);
    final doc = pw.Document(
      title: report.title,
      author: report.company,
      theme: await ReferencePrintStyle.theme(),
    );
    final table = <List<String>>[];
    for (final row in report.rows) {
      final cells = [
        for (final c in report.columns) (row[c.key] ?? '—').runes.toList(),
      ];
      final count = cells.fold<int>(
        1,
        (n, c) => n > ((c.length + 79) ~/ 80) ? n : ((c.length + 79) ~/ 80),
      );
      for (var i = 0; i < count; i++) {
        table.add([
          for (final c in cells)
            i * 80 >= c.length
                ? ''
                : String.fromCharCodes(
                    c.sublist(
                      i * 80,
                      (i + 1) * 80 < c.length ? (i + 1) * 80 : c.length,
                    ),
                  ),
        ]);
      }
    }
    doc.addPage(
      pw.MultiPage(
        pageFormat: ReferencePrintStyle.reportPageFormat,
        margin: const pw.EdgeInsets.all(22),
        maxPages: 1000,
        textDirection: pw.TextDirection.rtl,
        header: (context) => pw.Column(
          children: [
            pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(
                  color: ReferencePrintStyle.title,
                  width: 0.9,
                ),
                borderRadius: pw.BorderRadius.circular(7),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Flexible(
                    child: pw.Text(
                      report.company,
                      style: ReferencePrintStyle.text(size: 13, bold: true),
                    ),
                  ),
                  pw.SizedBox(width: 12),
                  pw.Flexible(
                    child: pw.Text(
                      report.title,
                      style: ReferencePrintStyle.text(
                        size: 14,
                        bold: true,
                        color: ReferencePrintStyle.title,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 8),
              child: pw.Text(
                '${report.from} — ${report.to} · ${report.currency}',
                style: ReferencePrintStyle.text(size: 10),
              ),
            ),
          ],
        ),
        footer: (c) => ReferencePrintStyle.footer(c),
        build: (_) => [
          if (report.rows.isEmpty)
            pw.Text(
              'لا توجد حركات مطابقة للفلاتر المحددة.',
              style: ReferencePrintStyle.text(size: 11),
            ),
          if (report.rows.isNotEmpty)
            pw.TableHelper.fromTextArray(
              headers: [for (final c in report.columns) c.title],
              data: table,
              headerStyle: ReferencePrintStyle.text(
                size: 9,
                bold: true,
                color: ReferencePrintStyle.title,
              ),
              cellStyle: ReferencePrintStyle.text(size: 8),
              headerDecoration: pw.BoxDecoration(
                color: ReferencePrintStyle.card,
              ),
              cellAlignment: pw.Alignment.centerRight,
              cellPadding: const pw.EdgeInsets.all(5),
              border: pw.TableBorder.all(
                color: ReferencePrintStyle.ink,
                width: 0.5,
              ),
            ),
          pw.SizedBox(height: 10),
          pw.Text(report.note, style: ReferencePrintStyle.text(size: 8)),
          if (report.excludedUndated > 0)
            pw.Text(
              'سجلات مستبعدة لغياب التاريخ: ${report.excludedUndated}',
              style: ReferencePrintStyle.text(size: 8),
            ),
        ],
      ),
    );
    return doc.save();
  }

  static Future<Uint8List> excel(ReportDataset report) async {
    _validate(report);
    final book = Excel.createExcel(), sheetName = 'التقرير';
    final sheet = book[sheetName];
    for (final values in [
      [report.company],
      [report.title],
      [report.from, report.to, report.currency],
      [for (final c in report.columns) c.title],
      ...[
        for (final row in report.rows)
          [for (final c in report.columns) row[c.key] ?? ''],
      ],
      [report.note],
    ]) {
      sheet.appendRow([for (final value in values) TextCellValue(value)]);
    }
    if (book.tables.containsKey('Sheet1')) book.delete('Sheet1');
    final bytes = await book.encodeAsync();
    if (bytes == null) throw StateError('report_excel_failed');
    return Uint8List.fromList(bytes);
  }

  static void _validate(ReportDataset r) {
    if (r.rows.length > 10000 ||
        r.columns.isEmpty ||
        r.columns.length > 12 ||
        r.rows.any((row) => row.values.any((v) => v.runes.length > 12000))) {
      throw StateError('report_layout_limit');
    }
  }
}

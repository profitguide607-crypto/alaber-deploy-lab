import 'dart:io';

import 'package:app/core/printing/reference_print_style.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/features/reports/financial_report_print.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Design proofs and pure format checks only. No transaction/invoice/order is
/// created, no DB is opened, and no live status or payment is manufactured.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('only document title follows actual application navy', () {
    expect(
      ReferencePrintStyle.title,
      PdfColor.fromInt(AberPalette.navy.toARGB32()),
    );
    expect(ReferencePrintStyle.card, PdfColor.fromHex('#D5D5D5'));
    expect(ReferencePrintStyle.label, PdfColor.fromHex('#989898'));
    expect(ReferencePrintStyle.ink, PdfColor.fromHex('#292929'));
    expect(ReferencePrintStyle.pageFormat.width, PdfPageFormat.a5.width);
    expect(ReferencePrintStyle.pageFormat.height, PdfPageFormat.a5.height);
  });
  test(
    'report paper is explicitly A4, separate from compact customer documents',
    () {
      expect(
        ReferencePrintStyle.reportPageFormat.width,
        PdfPageFormat.a4.width,
      );
      expect(
        ReferencePrintStyle.reportPageFormat.height,
        PdfPageFormat.a4.height,
      );
      expect(
        File('lib/features/reports/financial_report_print.dart')
            .readAsStringSync(),
        contains('pageFormat: ReferencePrintStyle.reportPageFormat'),
      );
      expect(
        File('lib/features/reports/financial_reports_screen_export.dart')
            .readAsStringSync(),
        contains('pageFormat: ReferencePrintStyle.reportPageFormat'),
      );
    },
  );
  test('mixed identifiers remain LTR and Arabic values remain RTL', () {
    expect(ReferencePrintStyle.direction('ABC-2026'), pw.TextDirection.ltr);
    expect(ReferencePrintStyle.direction('اسم الحقل'), pw.TextDirection.rtl);
  });
  test(
    'financial formatting changes presentation, never amount or currency',
    () {
      final frozen = {'balanceMinor': -1250, 'currency': 'JOD'};
      final result = FinancialReportPrint.fields(frozen, 'JOD').toList();
      expect(result.first.$1, 'الرصيد');
      expect(result.first.$2, contains('-1.250'));
      expect(frozen['balanceMinor'], -1250);
      expect(result.last.$2, 'JOD');
    },
  );
  test('nested financial details are retained without JSON/code dumps', () {
    final fields = FinancialReportPrint.fields({
      'تفصيل': [
        {'code': 'X'},
        {'code': 'Y'},
      ],
    }, 'YER').toList();
    expect(fields.length, 2);
    expect(fields.map((v) => v.$2), ['X', 'Y']);
    expect(fields.every((v) => !v.$1.contains('{')), true);
  });
  test(
    'reference-style blank design proof renders with licensed fonts',
    () async {
      final theme = await ReferencePrintStyle.theme();
      for (final paper in [
        ReferencePrintStyle.pageFormat,
        ReferencePrintStyle.reportPageFormat,
      ]) {
        final doc = pw.Document(title: 'معاينة تصميم فقط', theme: theme);
        doc.addPage(
          pw.MultiPage(
            pageFormat: paper,
            margin: ReferencePrintStyle.margin,
            textDirection: pw.TextDirection.rtl,
            footer: (context) => ReferencePrintStyle.footer(context),
            build: (_) => [
              pw.SizedBox(height: 12),
              pw.Center(
                child: pw.Text(
                  'ALABER',
                  style: ReferencePrintStyle.text(
                    size: paper == ReferencePrintStyle.pageFormat ? 18 : 36,
                    bold: true,
                  ),
                ),
              ),
              ReferencePrintStyle.heading('معاينة تصميم الطباعة'),
              ReferencePrintStyle.amount('—', caption: 'المبلغ · العملة'),
              for (final label in [
                'رقم المستند',
                'نوع المستند',
                'التاريخ والوقت',
                'اسم العميل',
                'العملة',
                'حالة المستند',
                'مرجع الطلب',
              ])
                ReferencePrintStyle.field(label, '—', compact: true),
              ReferencePrintStyle.notice(
                'معاينة تنسيق فارغة؛ ليست فاتورة أو معاملة أو إثبات دفع.',
              ),
            ],
          ),
        );
        final bytes = await doc.save();
        expect(bytes.take(5).toList(), [37, 80, 68, 70, 45]);
        expect(bytes.length, greaterThan(5000));
        expect(String.fromCharCodes(bytes), contains('/FontFile2'));
        const output = String.fromEnvironment('R21_PRINT_PROOF_DIR');
        if (output.isNotEmpty) {
          final directory = Directory(output)..createSync(recursive: true);
          final name = paper == ReferencePrintStyle.pageFormat
              ? 'mobile-print-design-proof'
              : 'a4-report-design-proof';
          File('${directory.path}/$name.pdf').writeAsBytesSync(bytes);
        }
      }
    },
  );
  test('print source preserves unofficial receipt and complete pagination', () {
    final source = File('lib/features/orders/local_order_receipt_print.dart')
        .readAsStringSync();
    expect(source, contains('officialStatusNotice'));
    expect(source, contains('maxPages: 1000'));
    expect(source, contains('TableHelper.fromTextArray'));
    expect(source, isNot(contains('لا يثبت الدفع\' : \'مدفوع')));
    final actions = File('lib/features/orders/local_order_receipt_actions.dart')
        .readAsStringSync();
    expect(actions, contains('showGuardedDocumentPreview'));
    final output = File('lib/core/printing/document_output_port.dart')
        .readAsStringSync();
    expect(output, contains('dpi: 300'));
    expect(output, contains('page-'));
    expect(output, isNot(contains('pages.take(1)')));
  });
}

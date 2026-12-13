import 'dart:convert';
import 'dart:typed_data';

import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';

import 'reference_print_style.dart';

/// Immutable presentation only. Values must come from a verified existing
/// record or displayed report; this type never calculates/post a transaction.
class DocumentSnapshot {
  DocumentSnapshot({
    required this.title,
    required this.companyName,
    required this.identity,
    required this.notice,
    this.logoBase64,
    this.amount,
    this.amountCaption = '',
    this.report = false,
    List<(String, String)> fields = const [],
    List<(String, List<(String, String)>)> sections = const [],
  }) : fields = List.unmodifiable(fields),
       sections = List.unmodifiable([
         for (final section in sections)
           (section.$1, List<(String, String)>.unmodifiable(section.$2)),
       ]);

  final String title, companyName, identity, notice, amountCaption;

  /// Optional company logo (data:image URI uploaded from company settings).
  /// Rendered as a small fixed-height box on the first page only.
  final String? logoBase64;
  final String? amount;
  final bool report;
  final List<(String, String)> fields;
  final List<(String, List<(String, String)>)> sections;
  PdfPageFormat get pageFormat => report
      ? ReferencePrintStyle.reportPageFormat
      : ReferencePrintStyle.pageFormat;

  Future<Uint8List> toPdf() async {
    if (title.trim().isEmpty ||
        identity.trim().isEmpty ||
        companyName.trim().isEmpty ||
        notice.trim().isEmpty ||
        fields.length + sections.length > 10000 ||
        [
          title,
          companyName,
          identity,
          notice,
          amount ?? '',
          amountCaption,
        ].any((v) => v.length > 20000) ||
        sections.any((v) => v.$1.length > 500)) {
      throw StateError('document_snapshot_invalid');
    }
    final all = [...fields, for (final section in sections) ...section.$2];
    if (all.length > 20000 ||
        all.any((v) => v.$1.length > 500 || v.$2.length > 20000)) {
      throw StateError('document_snapshot_limit');
    }
    final document = pw.Document(
      title: title,
      author: companyName,
      theme: await ReferencePrintStyle.theme(),
    );
    Iterable<pw.Widget> blocks(List<(String, String)> values) sync* {
      for (final value in values) {
        yield* ReferencePrintStyle.fieldBlocks(
          value.$1,
          value.$2,
          compact: !report,
        );
      }
    }

    document.addPage(
      pw.MultiPage(
        pageFormat: pageFormat,
        maxPages: 1000,
        margin: ReferencePrintStyle.margin,
        textDirection: pw.TextDirection.rtl,
        header: (context) => context.pageNumber == 1
            ? pw.SizedBox()
            : pw.Text(
                '$companyName — $identity',
                style: ReferencePrintStyle.text(size: 10),
              ),
        footer: (context) =>
            ReferencePrintStyle.footer(context, identity: identity),
        build: (_) => [
          if (logoBase64 != null)
            pw.Container(
              height: 36,
              width: 36,
              margin: const pw.EdgeInsets.only(bottom: 4),
              alignment: pw.Alignment.center,
              child: pw.Image(
                pw.MemoryImage(base64Decode(logoBase64!.split(',').last)),
                fit: pw.BoxFit.contain,
              ),
            ),
          pw.Center(
            child: pw.Text(
              companyName,
              style: ReferencePrintStyle.text(size: 15, bold: true),
            ),
          ),
          ReferencePrintStyle.heading(title),
          if (amount != null)
            ReferencePrintStyle.amount(amount!, caption: amountCaption),
          ...blocks(fields),
          for (final section in sections) ...[
            ReferencePrintStyle.section(section.$1),
            ...blocks(section.$2),
          ],
          ReferencePrintStyle.notice(notice),
        ],
      ),
    );
    return document.save();
  }
}

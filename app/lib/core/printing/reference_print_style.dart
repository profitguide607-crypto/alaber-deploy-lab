import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../theme/app_theme.dart';

/// Shared presentation contract, not a transaction generator. No network, DB,
/// payment status inference, foreign logo, reference-image text or sample data.
abstract final class ReferencePrintStyle {
  static PdfColor get title => PdfColor.fromInt(AberPalette.navy.toARGB32());
  static final ink = PdfColor.fromHex('#292929');
  static final label = PdfColor.fromHex('#989898');
  static final divider = PdfColor.fromHex('#E7E7E7');
  static final card = PdfColor.fromHex('#D5D5D5');
  // V6: المبلغ يُطبع بالكحلي/الأزرق بنفس لون النظام.
  static PdfColor get amountAccent =>
      PdfColor.fromInt(AberPalette.navy.toARGB32());
  // Compact customer documents; analytical reports keep their own A4 contract.
  static const pageFormat = PdfPageFormat.a5;
  static const reportPageFormat = PdfPageFormat.a4;
  // Compact one-page contract: reduced margins keep vouchers/invoices on a
  // single A5 page without touching identity, colors or fonts.
  static const margin = pw.EdgeInsets.symmetric(horizontal: 16, vertical: 14);

  static Future<pw.ThemeData> theme({ByteData? regular}) async {
    final base = pw.Font.ttf(
      regular ?? await rootBundle.load('assets/fonts/AlaberPrint-Regular.ttf'),
    );
    final display = pw.Font.ttf(
      await rootBundle.load('assets/fonts/AlaberPrint-Bold.ttf'),
    );
    final latin = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
    );
    return pw.ThemeData.withFont(
      base: base,
      bold: display,
      fontFallback: [latin],
    );
  }

  static pw.TextDirection direction(String value) =>
      RegExp(r'[\u0600-\u06ff]').hasMatch(value)
      ? pw.TextDirection.rtl
      : pw.TextDirection.ltr;

  static pw.TextStyle text({
    double size = 12,
    bool bold = false,
    PdfColor? color,
  }) => pw.TextStyle(
    fontSize: size,
    fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    color: color ?? ink,
    lineSpacing: 2,
  );

  static pw.Widget heading(String value, {double size = 20}) => pw.Container(
    width: double.infinity,
    padding: const pw.EdgeInsets.symmetric(vertical: 6),
    child: pw.Text(
      value,
      style: text(size: size, bold: true, color: title),
      textAlign: pw.TextAlign.center,
    ),
  );

  static pw.Widget amount(String value, {String? caption}) => pw.Container(
    padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    margin: const pw.EdgeInsets.only(top: 4, bottom: 8),
    width: double.infinity,
    decoration: pw.BoxDecoration(
      color: card,
      borderRadius: pw.BorderRadius.circular(14),
    ),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.center,
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.Flexible(
          child: pw.Text(
            value,
            style: text(size: 22, bold: true, color: amountAccent),
            textDirection: direction(value),
            textAlign: pw.TextAlign.center,
          ),
        ),
        if (caption != null) pw.SizedBox(width: 10),
        if (caption != null)
          pw.Flexible(
            child: pw.Text(
              caption,
              style: text(size: 17),
              textAlign: pw.TextAlign.center,
            ),
          ),
      ],
    ),
  );

  static pw.Widget field(
    String name,
    String value, {
    bool prominent = false,
    bool compact = false,
  }) => pw.Container(
    padding: pw.EdgeInsets.symmetric(vertical: compact ? 3 : 10, horizontal: 2),
    decoration: pw.BoxDecoration(
      border: pw.Border(bottom: pw.BorderSide(color: divider, width: 0.7)),
    ),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          flex: 5,
          child: pw.Text(
            name,
            style: text(size: compact ? 14 : 16, bold: true, color: label),
            textAlign: pw.TextAlign.right,
          ),
        ),
        pw.SizedBox(width: 12),
        pw.Expanded(
          flex: 6,
          child: pw.Text(
            value,
            style: text(
              size: prominent ? (compact ? 15 : 17) : (compact ? 14 : 16),
              bold: true,
            ),
            textDirection: direction(value),
            textAlign: pw.TextAlign.left,
          ),
        ),
      ],
    ),
  );

  /// Long values become consecutive, independently paginatable rows. Text is
  /// never truncated, and rune boundaries prevent splitting surrogate pairs.
  static Iterable<pw.Widget> fieldBlocks(
    String name,
    String value, {
    bool prominent = false,
    bool compact = false,
  }) sync* {
    final runes = value.runes.toList();
    if (runes.length <= 180) {
      yield field(name, value, prominent: prominent, compact: compact);
      return;
    }
    for (var i = 0; i < runes.length; i += 180) {
      final end = i + 180 < runes.length ? i + 180 : runes.length;
      yield field(
        i == 0 ? name : '$name (تابع)',
        String.fromCharCodes(runes.sublist(i, end)),
        prominent: prominent,
        compact: compact,
      );
    }
  }

  static pw.Widget notice(String value) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 6),
    child: pw.Text(
      value,
      style: text(size: 9, color: ink),
      textAlign: pw.TextAlign.right,
    ),
  );

  static pw.Widget footer(pw.Context context, {String identity = ''}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.only(top: 8),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Expanded(
              child: pw.Text(identity, style: text(size: 8, color: label)),
            ),
            pw.Text(
              '${context.pageNumber} / ${context.pagesCount}',
              style: text(size: 8, color: label),
              textDirection: pw.TextDirection.ltr,
            ),
          ],
        ),
      );

  static pw.Widget section(String value) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 18, bottom: 8),
    child: pw.Text(value, style: text(size: 14, bold: true)),
  );
}

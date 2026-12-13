part of 'local_order_receipt.dart';

/// Adapts only the existing frozen order representation. It never approves an
/// order, creates a sales invoice, asserts a payment, or changes any amounts.
extension _ReferenceOrderPrint on LocalOrderReceiptDocument {
  Future<Uint8List> _referencePdf({ByteData? fontData}) async {
    final theme = await ReferencePrintStyle.theme(regular: fontData);
    final document = pw.Document(
      title: 'إيصال طلب محلي $orderNumber',
      author: companyDisplayName,
      theme: theme,
    );
    final logoRef =
        '${company['logo_url'] ?? company['logoUrl'] ?? company['logo'] ?? ''}';
    pw.Widget? logo;
    if (RegExp(r'^data:image/(png|jpeg);base64,').hasMatch(logoRef) &&
        logoRef.length <= 5600000) {
      try {
        final bytes = base64Decode(logoRef.substring(logoRef.indexOf(',') + 1));
        await verifyCatalogImageContent(
          Uint8List.fromList(bytes),
          logoRef.startsWith('data:image/png') ? 'image/png' : 'image/jpeg',
        );
        logo = pw.Image(
          pw.MemoryImage(bytes),
          width: 142,
          height: 65,
          fit: pw.BoxFit.contain,
        );
      } catch (_) {
        // Invalid optional logo does not replace or invent a company identity.
        logo = null;
      }
    }
    final fields = <pw.Widget>[
      if (logo != null) pw.Center(child: logo),
      if (companyDisplayName.isNotEmpty)
        pw.Center(
          child: pw.Text(
            companyDisplayName,
            style: ReferencePrintStyle.text(size: 18, bold: true),
          ),
        ),
      for (final key in ['phone', 'address_line'])
        if ('${company[key] ?? ''}'.trim().isNotEmpty)
          pw.Center(
            child: pw.Text(
              '${company[key]}',
              style: ReferencePrintStyle.text(size: 10),
            ),
          ),
      if (company['address_line'] == null &&
          '${company['addressLine'] ?? company['address'] ?? ''}'
              .trim()
              .isNotEmpty)
        pw.Center(
          child: pw.Text(
            '${company['addressLine'] ?? company['address']}',
            style: ReferencePrintStyle.text(size: 10),
          ),
        ),
      ReferencePrintStyle.heading('إيصال الطلب'),
      ReferencePrintStyle.amount(_money(totalMinor), caption: currency),
      ReferencePrintStyle.field('رقم الطلب', orderNumber, compact: true),
      ReferencePrintStyle.field('الحالة', _statusLabel, compact: true),
      if (createdAt != null && createdAt!.isNotEmpty)
        ReferencePrintStyle.field('تاريخ الطلب', _displayDate, compact: true),
      ReferencePrintStyle.field(
        'العملة',
        currency.isEmpty ? '—' : currency,
        compact: true,
      ),
      ReferencePrintStyle.notice(officialStatusNotice),
      ReferencePrintStyle.section('تفاصيل الأصناف'),
    ];
    document.addPage(
      pw.MultiPage(
        pageFormat: ReferencePrintStyle.pageFormat,
        maxPages: 1000,
        margin: ReferencePrintStyle.margin,
        textDirection: pw.TextDirection.rtl,
        header: (context) => context.pageNumber == 1
            ? pw.SizedBox()
            : pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 10),
                child: pw.Text(
                  '$companyDisplayName — $orderNumber',
                  style: ReferencePrintStyle.text(size: 10),
                ),
              ),
        footer: (context) =>
            ReferencePrintStyle.footer(context, identity: orderNumber),
        build: (_) => [
          ...fields,
          if (lines.isEmpty)
            ReferencePrintStyle.notice(
              'لا توجد تفاصيل أصناف في البيانات المحلية.',
            )
          else
            pw.TableHelper.fromTextArray(
              headers: ['الصنف', 'الكمية', 'سعر الوحدة', 'الإجمالي'],
              data: [
                for (final line in lines)
                  [
                    '${line['name_snapshot'] ?? line['product_name'] ?? line['sku_snapshot'] ?? line['sku'] ?? 'صنف'}',
                    '${line['quantity'] ?? '—'}',
                    _money((line['unit_price_minor'] as num?)?.toInt()),
                    _money(
                      (line['line_total_minor'] as num?)?.toInt() ??
                          ((line['unit_price_minor'] is num &&
                                  line['quantity'] is num)
                              ? (line['unit_price_minor'] as num).toInt() *
                                    (line['quantity'] as num).toInt()
                              : null),
                    ),
                  ],
              ],
              headerStyle: ReferencePrintStyle.text(size: 10, bold: true),
              cellStyle: ReferencePrintStyle.text(size: 10, bold: true),
              headerDecoration: pw.BoxDecoration(
                color: ReferencePrintStyle.card,
              ),
              border: pw.TableBorder(
                horizontalInside: pw.BorderSide(
                  color: ReferencePrintStyle.divider,
                  width: 0.7,
                ),
              ),
              cellPadding: const pw.EdgeInsets.symmetric(
                horizontal: 5,
                vertical: 10,
              ),
              columnWidths: {
                0: const pw.FlexColumnWidth(3),
                1: const pw.FlexColumnWidth(1),
                2: const pw.FlexColumnWidth(2),
                3: const pw.FlexColumnWidth(2),
              },
              cellAlignment: pw.Alignment.centerRight,
            ),
          ReferencePrintStyle.field(
            'رسوم التوصيل',
            '${_money(deliveryFee)} $currency',
            compact: true,
          ),
          ..._taxPdfRows(ReferencePrintStyle.text(size: 11)),
          if (totalMinor != null)
            ReferencePrintStyle.field(
              'الإجمالي',
              '${_money(totalMinor)} $currency',
              prominent: true,
              compact: true,
            ),
          ReferencePrintStyle.notice(
            'لا تُستخدم هذه الوثيقة كفاتورة أو سند قبض. '
            'الاعتماد الرسمي يصدر من النظام بعد قبول الطلب.',
          ),
        ],
      ),
    );
    return document.save();
  }
}

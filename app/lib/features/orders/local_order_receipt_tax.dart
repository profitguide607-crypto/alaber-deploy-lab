part of 'local_order_receipt.dart';

/// Presentation only: amounts come from the validated frozen order snapshot.
/// The receipt remains unofficial and never becomes evidence of payment.
extension _LocalReceiptTax on LocalOrderReceiptDocument {
  List<String> get _taxDetails {
    final q = taxSnapshot;
    if (q == null) return const [];
    final details = <String>[
      'قيمة البضائع قبل الخصم: ${_money(q['subtotal_minor'] as int)} $currency',
      'خصم البضائع: ${_money(q['discount_minor'] as int)} $currency',
    ];
    if (q['display_mode'] != 'none') {
      details.add('ضريبة المبيعات: ${_money(q['tax_minor'] as int)} $currency');
      details.add(
        q['price_mode'] == 'inclusive'
            ? 'الضريبة مشمولة في السعر؛ ليست إضافة ثانية على الإجمالي.'
            : 'الضريبة مضافة إلى السعر بعد الخصم.',
      );
    }
    if (q['display_mode'] == 'line') {
      final source = {
        for (final line in lines)
          '${line['variantId'] ?? line['variant_id']}': line,
      };
      for (final line in (q['lines'] as List).whereType<Map>()) {
        final item = source['${line['product_id']}'];
        final label =
            item?['name_snapshot'] ??
            item?['product_name'] ??
            item?['sku_snapshot'] ??
            line['product_id'];
        details.add(
          '$label · ضريبة السطر: ${_money(line['tax_minor'] as int)} $currency',
        );
      }
      details.add(
        'ضريبة خدمة التوصيل: ${_money(q['delivery_tax_minor'] as int)} $currency',
      );
    }
    return details;
  }

  List<pw.Widget> _taxPdfRows(pw.TextStyle style) => [
    for (final detail in _taxDetails)
      pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 5),
        child: pw.Text(detail, style: style, textAlign: pw.TextAlign.right),
      ),
  ];
}

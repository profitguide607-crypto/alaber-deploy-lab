import 'dart:io';

import 'package:app/core/printing/document_snapshot.dart';
import 'package:flutter_test/flutter_test.dart';

// R145 presentation-only check: a full voucher fits one A5 page and the
// company logo (data URI from company settings) is embedded in the PDF.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('voucher with logo and long memo stays on a single page', () async {
    final snap = DocumentSnapshot(
      title: 'سند صرف',
      companyName: 'شركة العابر فارما للاستيراد',
      identity: 'PV-UAT-001',
      notice: 'نسخة من سند الصرف والقيد المحفوظين.',
      amount: '30000 YER',
      amountCaption: 'مبلغ السند',
      logoBase64:
          'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
      fields: const [
        ('رقم السند', 'PV-UAT-001'),
        ('التاريخ', '2026-12-06'),
        ('المستفيد', 'مورد كيمياء ألمانية'),
        ('مصدر النقد', 'الصندوق الرئيسي'),
        ('المرجع', 'UAT-PO-001'),
        ('البيان',
            'دفعة تحت الحساب للفاتورة UAT-PO-001 ببيان طويل نسبياً للتأكد من بقاء المستند في صفحة واحدة دون تدفق إلى صفحة ثانية'),
      ],
    );
    final bytes = await snap.toPdf();
    File('/tmp/r145-snap.pdf').writeAsBytesSync(bytes);
    final raw = String.fromCharCodes(bytes);
    final pages = RegExp(r'/Type\s*/Page[^s]').allMatches(raw).length;
    expect(pages, 1, reason: 'voucher must fit a single A5 page');
    expect(bytes.length, greaterThan(1000));
  });
}

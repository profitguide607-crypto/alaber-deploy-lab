part of 'manual_sales_screen.dart';

class _ManualSalesLineDraft {
  String? variantId;
  final quantity = TextEditingController(text: '1');
  final unitPrice = TextEditingController(text: '0');
  // R173: خصم وضريبة البند بنفس فلسفة فاتورة المشتريات (_LineDraft).
  final discountBp = TextEditingController();
  final taxBp = TextEditingController();
  void dispose() {
    quantity.dispose();
    unitPrice.dispose();
    discountBp.dispose();
    taxBp.dispose();
  }
}

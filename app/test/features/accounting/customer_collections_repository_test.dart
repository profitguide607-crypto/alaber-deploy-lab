import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/accounting/customer_collections_repository.dart';

void main() {
  test('maps open invoice amounts without losing minor-unit precision', () {
    final invoice = OpenSalesInvoice.fromJson({
      'id': 'invoice-17',
      'invoice_number': 'INV-2026-0017',
      'order_number': 'ORD-2026-0017',
      'customer_name': 'عميل تجريبي',
      'currency': 'JOD',
      'total_minor': 123456,
      'paid_minor': 3456,
      'outstanding_minor': 120000,
      'issued_at': '2026-10-17T08:00:00.000Z',
    });

    expect(invoice.id, 'invoice-17');
    expect(invoice.currency, 'JOD');
    expect(invoice.totalMinor, 123456);
    expect(invoice.paidMinor, 3456);
    expect(invoice.outstandingMinor, 120000);
    expect(invoice.outstandingMinor + invoice.paidMinor, invoice.totalMinor);
  });
}

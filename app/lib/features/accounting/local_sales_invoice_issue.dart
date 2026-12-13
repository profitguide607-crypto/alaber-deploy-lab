part of 'local_sales_accounting.dart';

extension LocalSalesInvoiceIssue on LocalSalesAccounting {
  Map<String, dynamic> issue(Map<String, dynamic> order) {
    final company = '${order['company_id']}';
    final id = '${order['id']}';
    final existing = invoice(company, id);
    if (existing != null) return existing;
    final subtotal = number(order['subtotal_minor']);
    final shipping = number(order['delivery_fee_minor'] ?? 0);
    final total = number(order['total_minor']);
    final snapshot = LocalSalesTax.snapshot(order);
    final netGoods = snapshot == null
        ? subtotal
        : number(snapshot['net_products_minor']);
    final netShipping = snapshot == null
        ? shipping
        : number(snapshot['net_delivery_minor']);
    final tax = snapshot == null ? 0 : number(snapshot['tax_minor']);
    if (tax > 0) {
      final ledger = LocalSalesTaxPolicy(
        store,
        company,
      ).account('${snapshot!['tax_account_id']}');
      if (ledger['code'] != snapshot['tax_account_code']) {
        throw StateError('tax_account_changed');
      }
    }
    if (subtotal <= 0 ||
        shipping < 0 ||
        total != netGoods + netShipping + tax ||
        order['delivery_pending'] == true) {
      throw StateError('invoice_amount_invalid');
    }
    final items = (order['items'] as List? ?? []).whereType<Map>().toList();
    final sum = items.fold<int>(
      0,
      (total, line) =>
          total + number(line['quantity']) * number(line['unit_price_minor']),
    );
    if (items.isEmpty ||
        items.any(
          (line) =>
              number(line['quantity']) <= 0 ||
              number(line['unit_price_minor']) < 0,
        ) ||
        sum != subtotal) {
      throw StateError('invoice_lines_invalid');
    }
    final currency = '${order['currency'] ?? ''}';
    if (currency.isEmpty) throw StateError('currency_required');
    final entry = saleEntry(
      id: 'sale:$company:$id',
      companyId: company,
      currency: currency,
      subtotal: netGoods,
      shipping: netShipping,
      tax: tax,
      taxAccount:
          snapshot?['tax_account_code']?.toString() ??
          DefaultChart.codeTaxSales,
      paid: 0,
      cost: 0,
      at: DateTime.now().toUtc(),
      receivable: account(company, ChartRole.receivableGeneral),
      revenue: account(company, ChartRole.revenueStore),
      shippingRevenue: account(company, ChartRole.revenueShipping),
    );
    final row = {
      ...order,
      'id': '$company:$id',
      'order_id': id,
      'status': 'issued',
      'paid_minor': 0,
      'tax_minor': tax,
      'net_products_minor': netGoods,
      'net_delivery_minor': netShipping,
      'tax_display_mode': snapshot?['display_mode'] ?? 'none',
      'balance_minor': total,
      'recognition_status': awaitsReceipt(order)
          ? 'awaiting_receipt'
          : 'recognized',
      'invoice_number': order['order_number'] ?? id,
    };
    store.database.transaction(() {
      if (!awaitsReceipt(order)) {
        post(entry, customer: order['customer_id']?.toString());
      }
      store.put(type: 'local_sales_invoice', id: '$company:$id', payload: row);
    });
    return row;
  }
}

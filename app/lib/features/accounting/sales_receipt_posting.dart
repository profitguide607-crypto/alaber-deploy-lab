part of 'local_sales_accounting.dart';

/// Recognition policy is stamped only on new local-only orders. Existing issued
/// invoices retain their original recognition and are never posted a second time.
extension SalesReceiptPosting on LocalSalesAccounting {
  bool awaitsReceipt(Map<String, dynamic> row) =>
      row['recognition_policy'] == 'on_receipt_v1' &&
      row['recognized_at'] == null;

  String advanceAccount(String company) {
    final matches = store
        .list('ledger_account')
        .where(
          (r) => r['_company'] == company && r['role'] == 'customer_advances',
        )
        .toList();
    if (matches.isNotEmpty) return account(company, 'customer_advances');
    final parent = store.get('ledger_account', '$company:2000');
    if (parent == null ||
        parent['account_type'] != 'liability' ||
        parent['is_posting'] == 1 ||
        parent['is_posting'] == true) {
      throw StateError('advances_parent_requires_configuration');
    }
    if (store
        .list('ledger_account')
        .any((r) => r['_company'] == company && r['code'] == '2510')) {
      throw StateError('advances_code_requires_configuration');
    }
    final row = const ChartAccount(
      code: '2510',
      nameAr: 'دفعات العملاء المقدمة',
      nameEn: 'Customer advances',
      type: 'liability',
      normalBalance: 'credit',
      posting: true,
      parent: '2000',
      role: 'customer_advances',
    ).toRow(company);
    store.put(type: 'ledger_account', id: '$company:2510', payload: row);
    return account(company, 'customer_advances');
  }

  JournalEntry shipmentEntry(StockMove move) {
    final value = move.totalCost;
    return JournalEntry(
      id: 'stock:${move.id}',
      companyId: move.companyId,
      currency: move.currency,
      memo: 'بضاعة لدى التوصيل قبل الاستلام',
      bookedAt: move.at,
      lines: [
        JournalLine(
          account: account(move.companyId, ChartRole.inventoryTransit),
          debit: value,
        ),
        JournalLine(
          account: account(move.companyId, ChartRole.inventoryMain),
          credit: value,
        ),
      ],
    );
  }

  void recognizeAtReceipt(Map<String, dynamic> order) {
    final company = '${order['company_id']}', id = '${order['id']}';
    final row = invoice(company, id);
    if (row == null) throw StateError('invoice_required');
    if (!awaitsReceipt(row)) return; // legacy or already recognized
    final paid = number(row['paid_minor']);
    final total = number(row['total_minor']);
    if (paid < 0 || paid > total) throw StateError('invoice_amount_invalid');
    final snapshot = LocalSalesTax.snapshot(row);
    if (number(row['tax_minor'] ?? 0) > 0) {
      if (snapshot == null) throw StateError('tax_snapshot_required');
      final ledger = LocalSalesTaxPolicy(
        store,
        company,
      ).account('${snapshot['tax_account_id']}');
      if (ledger['code'] != snapshot['tax_account_code']) {
        throw StateError('tax_account_changed');
      }
    }
    post(
      saleEntry(
        id: 'sale:$company:$id',
        companyId: company,
        currency: '${row['currency']}',
        subtotal: number(row['net_products_minor'] ?? row['subtotal_minor']),
        shipping: number(
          row['net_delivery_minor'] ?? row['delivery_fee_minor'] ?? 0,
        ),
        tax: number(row['tax_minor'] ?? 0),
        taxAccount:
            snapshot?['tax_account_code']?.toString() ??
            DefaultChart.codeTaxSales,
        paid: 0,
        cost: 0,
        at: DateTime.now().toUtc(),
        receivable: account(company, ChartRole.receivableGeneral),
        revenue: account(company, ChartRole.revenueStore),
        shippingRevenue: account(company, ChartRole.revenueShipping),
      ),
      customer: row['customer_id']?.toString(),
    );
    if (paid > 0) {
      post(
        JournalEntry(
          id: 'advance-release:$company:$id',
          companyId: company,
          currency: '${row['currency']}',
          memo: 'تسوية دفعة مقدمة عند الاستلام',
          bookedAt: DateTime.now().toUtc(),
          lines: [
            JournalLine(account: advanceAccount(company), debit: paid),
            JournalLine(
              account: account(company, ChartRole.receivableGeneral),
              credit: paid,
            ),
          ],
        ),
        customer: row['customer_id']?.toString(),
      );
    }
    final moves = StockBook(store)
        .moves(companyId: company)
        .where((m) => m.id.startsWith('sale:$company:$id:'))
        .toList();
    final expected = (row['items'] as List).length;
    if (moves.length != expected) throw StateError('shipment_stock_missing');
    final cost = moves.fold<int>(0, (sum, m) => sum + m.totalCost);
    if (cost > 0) {
      post(
        JournalEntry(
          id: 'receipt-cost:$company:$id',
          companyId: company,
          currency: '${row['currency']}',
          memo: 'تكلفة البضاعة المستلمة',
          bookedAt: DateTime.now().toUtc(),
          lines: [
            JournalLine(account: account(company, ChartRole.cogs), debit: cost),
            JournalLine(
              account: account(company, ChartRole.inventoryTransit),
              credit: cost,
            ),
          ],
        ),
        customer: row['customer_id']?.toString(),
      );
    }
    store.put(
      type: 'local_sales_invoice',
      id: '$company:$id',
      payload: {
        ...row,
        'recognized_at': DateTime.now().toUtc().toIso8601String(),
        'recognition_status': 'recognized',
      },
    );
  }
}

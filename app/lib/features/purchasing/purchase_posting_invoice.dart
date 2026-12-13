part of 'purchase_posting.dart';

extension PurchaseInvoicePosting on PurchasePostingEngine {
  PurchasePosting postInvoice({
    required String invoiceId,
    required String companyId,
    required String supplierId,
    required String warehouseId,
    required String currency,
    required List<PurchaseLineInput> lines,
    required int rateMicro,
    bool cash = false,
    String? paymentAccount,
    String? actor,
    String? expectedFinancialFingerprint,
    DateTime? at,
  }) => store.database.transaction(() {
    if (invoiceId.isEmpty ||
        supplierId.isEmpty ||
        warehouseId.isEmpty ||
        actor == null ||
        actor.isEmpty) {
      throw StateError('purchase_identity_required');
    }
    final signature = _signature(
      'invoice',
      companyId,
      supplierId,
      warehouseId,
      currency,
      lines,
      rateMicro,
      cash,
      paymentAccount,
      null,
    );
    final key = '$companyId:$invoiceId';
    final old = store.get(PurchasePostingEngine.invoiceType, key);
    if (old != null) return _saved(old, signature);
    final when = (at ?? DateTime.now()).toUtc();
    final preview = previewInvoice(
      companyId: companyId,
      currency: currency,
      lines: lines,
      rateMicro: rateMicro,
      cash: cash,
      supplierId: supplierId,
      paymentAccount: paymentAccount,
      at: when,
    );
    if (expectedFinancialFingerprint == null ||
        preview.financialFingerprint != expectedFinancialFingerprint) {
      throw StateError('purchase_reviewed_basis_changed');
    }
    final acc = accountsFor(companyId);
    _supplierAccount(companyId, supplierId, acc.supplierPayable);
    final base = preview.entry.currency;
    final book = StockBook(store);
    book.reconcileInventory(
      companyId: companyId,
      currency: base,
      inventoryAccount: acc.inventory,
    );
    final savedLines = <Map<String, dynamic>>[];
    final moves = <StockMove>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i], snapshot = preview.lines[i];
      final warehouse = line.warehouseId ?? warehouseId;
      _purchaseScope(companyId, warehouse, line.productId, base);
      final value = _integer(snapshot['inventory_base_minor']);
      final move = StockMove(
        id: 'purchase:$companyId:$invoiceId:${line.productId}',
        companyId: companyId,
        warehouseId: warehouse,
        productId: line.productId,
        kind: StockMoveKind.receipt,
        quantity: line.quantity,
        unitCost: value ~/ line.quantity,
        totalCostMinor: value,
        currency: base,
        at: when,
      );
      moves.add(move);
      savedLines.add({
        ...snapshot,
        'warehouse_id': warehouse,
        'stock_move_id': move.id,
      });
    }
    final entry = JournalEntry(
      id: 'purchase:$companyId:$invoiceId',
      companyId: companyId,
      currency: base,
      memo: 'فاتورة مشتريات $invoiceId',
      lines: preview.entry.lines,
      bookedAt: when,
    );
    _journal(
      entry,
    ); // Exactly one journal, including net inventory and input tax.
    for (final move in moves) {
      _write(StockBook.type, move.id, {
        ...move.toJson(),
        'document_journal_id': entry.id,
        'posting_contract': PurchasePostingEngine.contract,
      });
    }
    final control = cash
        ? (paymentAccount ?? acc.cashOrBank)
        : _supplierAccount(companyId, supplierId, acc.supplierPayable);
    if (!cash) {
      _write(
        PurchasePostingEngine.supplierLedgerType,
        'purchase:$companyId:$invoiceId',
        {
          'id': 'purchase:$companyId:$invoiceId',
          'company_id': companyId,
          'supplier_id': supplierId,
          'invoice_id': invoiceId,
          'journal_id': entry.id,
          'account_code': control,
          'currency': currency,
          'debit': 0,
          'credit': preview.total,
          'base_debit': 0,
          'base_credit': preview.totalBase,
          'functional_currency': base,
          'at': when.toIso8601String(),
          'posting_contract': PurchasePostingEngine.contract,
        },
      );
    }
    final row = <String, dynamic>{
      'id': invoiceId,
      'company_id': companyId,
      'supplier_id': supplierId,
      'warehouse_id': warehouseId,
      'currency': currency,
      'functional_currency': base,
      'rate_micro': rateMicro,
      'exchange_snapshot': preview.exchange,
      'cost_adjustments': preview.adjustments,
      if (preview.cashEvidence.isNotEmpty)
        'cash_evidence': preview.cashEvidence,
      'reviewed_financial_fingerprint': expectedFinancialFingerprint,
      'subtotal_minor': preview.subtotal,
      'tax_minor': preview.tax,
      'total_minor': preview.total,
      'total_base_minor': preview.totalBase,
      'journal_total_minor': entry.totalDebit,
      'cash': cash,
      'payment_account': control,
      'inventory_account': acc.inventory,
      'input_tax_account': acc.inputTax,
      'journal_id': entry.id,
      'lines': savedLines,
      'posting_contract': PurchasePostingEngine.contract,
      'request_hash': signature,
      'created_by': actor,
      'created_at': when.toIso8601String(),
      'status': 'posted',
    };
    _write(PurchasePostingEngine.invoiceType, key, row);
    if (preview.cashEvidence.isNotEmpty) {
      _recordDirectPurchaseCash(row, preview.cashEvidence, actor);
    }
    _write('audit_event', 'purchase:$companyId:$invoiceId', {
      'action': 'local_purchase_posted',
      'actor_id': actor,
      'company_id': companyId,
      'document_id': invoiceId,
      'journal_id': entry.id,
      'at': when.toIso8601String(),
    });
    // Independent value/journal reconciliation is still inside the savepoint.
    book.reconcileInventory(
      companyId: companyId,
      currency: base,
      inventoryAccount: acc.inventory,
    );
    for (final line in savedLines) {
      book.valuation(
        companyId: companyId,
        warehouseId: '${line['warehouse_id']}',
        productId: '${line['product_id']}',
        currency: base,
        inventoryAccount: acc.inventory,
      );
    }
    return _saved(row, signature);
  });

  void _purchaseScope(
    String company,
    String warehouse,
    String product,
    String base,
  ) {
    final w = store.get('warehouse', warehouse),
        p = store.get('product', product);
    if (w == null ||
        (w['company_id'] ?? w['_company']) != company ||
        w['is_active'] == false ||
        w['is_active'] == 0 ||
        p == null ||
        p['company_id'] != company ||
        p['warehouse_id'] != warehouse) {
      throw StateError('purchase_product_scope_invalid');
    }
    final rows = store
        .list(StockBook.type)
        .where(
          (r) =>
              r['company_id'] == company &&
              r['warehouse_id'] == warehouse &&
              r['product_id'] == product,
        )
        .toList();
    if (rows.any((r) => r['currency'] != base)) {
      throw StateError('stock_currency_conversion_required');
    }
    if (!rows.any((r) => r['kind'] == 'receipt') &&
        _integer(p['stock'] ?? p['stock_qty'] ?? p['quantity'] ?? 0) != 0) {
      throw StateError('stock_opening_receipt_required');
    }
  }
}

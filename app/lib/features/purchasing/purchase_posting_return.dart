part of 'purchase_posting.dart';

extension PurchaseReturnPosting on PurchasePostingEngine {
  int _share(int value, int before, int quantity, int total) {
    if (before < 0 ||
        quantity <= 0 ||
        before + quantity > total ||
        total <= 0) {
      throw StateError('purchase_return_quantity_invalid');
    }
    final v = BigInt.from(value), d = BigInt.from(total);
    return _safe(
      v * BigInt.from(before + quantity) ~/ d - v * BigInt.from(before) ~/ d,
    );
  }

  PurchasePosting previewReturn({
    required String invoiceId,
    required String companyId,
    required String supplierId,
    required String warehouseId,
    required String currency,
    required List<PurchaseLineInput> lines,
    required int rateMicro,
    bool linkedFinancialReturn = false,
    String refundAccount = '',
    String refundReference = '',
    int? refundRateMicro,
    DateTime? at,
  }) {
    final original = store.get(
      PurchasePostingEngine.invoiceType,
      '$companyId:$invoiceId',
    );
    if (original == null) throw StateError('purchase_invoice_not_found');
    if (original['cash_evidence'] != null && !linkedFinancialReturn) {
      throw StateError('purchase_foreign_cash_return_requires_linked_refund');
    }
    // Do not reduce the original liability after settlement/revaluation using
    // its old basis. The integrated refund/credit-note path remains a gate.
    if (!linkedFinancialReturn &&
        store
            .list(PurchaseMonetaryPosition.eventType)
            .any(
              (r) =>
                  r['company_id'] == companyId && r['invoice_id'] == invoiceId,
            )) {
      throw StateError(
        'purchase_return_after_monetary_operation_requires_review',
      );
    }
    if (original['posting_contract'] != PurchasePostingEngine.contract) {
      throw StateError('purchase_history_requires_review');
    }
    _saved(original, '${original['request_hash']}');
    final base = _base(companyId);
    if (original['supplier_id'] != supplierId ||
        original['warehouse_id'] != warehouseId ||
        original['currency'] != currency ||
        original['functional_currency'] != base ||
        original['rate_micro'] != rateMicro ||
        original['status'] != 'posted') {
      throw StateError('purchase_return_original_scope_required');
    }
    if (lines.isEmpty ||
        lines.length > 100 ||
        lines.map((l) => l.productId).toSet().length != lines.length) {
      throw StateError('purchase_return_quantity_invalid');
    }
    if (original['cash'] == true) {
      _paymentAccount(companyId, '${original['payment_account']}', base);
    } else {
      _supplierAccount(companyId, supplierId, '${original['payment_account']}');
    }
    final used = <String, int>{};
    for (final prior in store.list(PurchasePostingEngine.returnType)) {
      if (prior['company_id'] != companyId ||
          prior['invoice_id'] != invoiceId) {
        continue;
      }
      if (prior['posting_contract'] != PurchasePostingEngine.contract ||
          prior['status'] != 'posted') {
        throw StateError('purchase_history_requires_review');
      }
      _saved(prior, '${prior['request_hash']}');
      for (final line in _lines(prior)) {
        final key = '${line['product_id']}';
        used[key] = (used[key] ?? 0) + _integer(line['quantity']);
      }
    }
    final snapshots = <Map<String, dynamic>>[];
    final originalLines = _lines(original);
    final book = StockBook(store);
    final inventoryAccount = '${original['inventory_account']}';
    for (final requested in lines) {
      final matches = originalLines
          .where((l) => l['product_id'] == requested.productId)
          .toList();
      if (matches.length != 1 || requested.quantity <= 0) {
        throw StateError('purchase_return_quantity_invalid');
      }
      final line = matches.single;
      final warehouse = '${line['warehouse_id']}';
      if ((requested.warehouseId ?? warehouseId) != warehouse) {
        throw StateError('purchase_return_original_scope_required');
      }
      final before = used[requested.productId] ?? 0;
      final total = _integer(line['quantity']);
      if (before + requested.quantity > total) {
        throw StateError('purchase_return_exceeds_invoiced');
      }
      final supplierLineBase = _integer(
        line['supplier_base_minor'] ??
            _safe(
              BigInt.from(_integer(line['inventory_base_minor'])) +
                  BigInt.from(_integer(line['tax_base_minor'])),
            ),
      );
      final supplierBase = _share(
        supplierLineBase,
        before,
        requested.quantity,
        total,
      );
      final allocated = <String, int>{
        for (final key in [
          'net_minor',
          'tax_minor',
          'discount',
          'inventory_base_minor',
          'tax_base_minor',
        ])
          key: _share(_integer(line[key]), before, requested.quantity, total),
      };
      _purchaseScope(companyId, warehouse, requested.productId, base);
      final valuation = book.valuation(
        companyId: companyId,
        warehouseId: warehouse,
        productId: requested.productId,
        currency: base,
        inventoryAccount: inventoryAccount,
      );
      final carrying = valuation.costFor(requested.quantity);
      final originalCost = allocated['inventory_base_minor']!;
      final variance = _signed(
        BigInt.from(carrying) - BigInt.from(originalCost),
      );
      snapshots.add({
        ...line,
        ...allocated,
        'quantity': requested.quantity,
        'returned_before': before,
        'original_quantity': total,
        'inventory_base_minor': carrying,
        'original_inventory_base_minor': originalCost,
        'supplier_base_minor': supplierBase,
        'inventory_variance_minor': variance,
        'source_stock_move_id': line['stock_move_id'],
      });
    }
    final net = _sum(snapshots, 'net_minor'),
        tax = _sum(snapshots, 'tax_minor');
    final inventory = _sum(snapshots, 'inventory_base_minor');
    final inputTax = _sum(snapshots, 'tax_base_minor');
    final totalBase = _sum(snapshots, 'supplier_base_minor');
    final originalCost = _sum(snapshots, 'original_inventory_base_minor');
    final originalAdjustments = original['cost_adjustments'] as Map?;
    final oldRounding = originalAdjustments?['rounding'];
    final adjustments = _adjustments(
      company: companyId,
      currency: base,
      inventoryVariance: _signed(
        BigInt.from(inventory) - BigInt.from(originalCost),
      ),
      rounding: _signed(
        BigInt.from(originalCost) +
            BigInt.from(inputTax) -
            BigInt.from(totalBase),
      ),
      originalRounding: oldRounding is Map
          ? Map<String, dynamic>.from(oldRounding)
          : null,
    );
    final payment = '${original['payment_account']}';
    if (original['cash'] == true) _paymentAccount(companyId, payment, base);
    final entry = JournalEntry(
      id: 'purchase-return:$companyId:preview',
      companyId: companyId,
      currency: base,
      memo: 'معاينة مردود على مستند أصلي',
      bookedAt: DateTime.now().toUtc(),
      lines: [
        if (totalBase > 0) JournalLine(account: payment, debit: totalBase),
        if (inventory > 0)
          JournalLine(account: inventoryAccount, credit: inventory),
        if (inputTax > 0)
          JournalLine(
            account: '${original['input_tax_account']}',
            credit: inputTax,
          ),
        ..._adjustmentLines(adjustments),
      ],
    );
    _validateEntry(entry);
    final legacy = PurchasePosting(
      entry: entry,
      subtotal: net,
      tax: tax,
      total: _safe(BigInt.from(net) + BigInt.from(tax)),
      totalBase: totalBase,
      adjustments: adjustments,
      exchange: Map<String, dynamic>.from(original['exchange_snapshot'] as Map),
      lines: snapshots,
    );
    return linkedFinancialReturn
        ? _withReturnFinance(
            legacy,
            original,
            (at ?? DateTime.now()).toUtc(),
            refundAccount,
            refundReference,
            refundRateMicro,
          )
        : legacy;
  }

  PurchasePosting postReturn({
    required String returnId,
    required String invoiceId,
    required String companyId,
    required String supplierId,
    required String warehouseId,
    required String currency,
    required List<PurchaseLineInput> lines,
    required int rateMicro,
    String? actor,
    String? expectedFinancialFingerprint,
    DateTime? at,
    bool linkedFinancialReturn = false,
    String refundAccount = '',
    String refundReference = '',
    int? refundRateMicro,
  }) => store.database.transaction(() {
    if (returnId.isEmpty || actor == null || actor.isEmpty) {
      throw StateError('purchase_identity_required');
    }
    final originalSignature = _signature(
      'return',
      companyId,
      supplierId,
      warehouseId,
      currency,
      lines,
      rateMicro,
      false,
      null,
      invoiceId,
    );
    final signature = linkedFinancialReturn
        ? _monetaryHash({
            'original_signature': originalSignature,
            'refund_account': refundAccount,
            'refund_reference': refundReference.trim(),
            'refund_rate_micro': refundRateMicro,
            'return_finance': true,
          })
        : originalSignature;
    final when = (at ?? DateTime.now()).toUtc();
    final key = '$companyId:$returnId';
    final old = store.get(PurchasePostingEngine.returnType, key);
    if (old != null) return _saved(old, signature);
    final preview = previewReturn(
      invoiceId: invoiceId,
      companyId: companyId,
      supplierId: supplierId,
      warehouseId: warehouseId,
      currency: currency,
      lines: lines,
      rateMicro: rateMicro,
      linkedFinancialReturn: linkedFinancialReturn,
      refundAccount: refundAccount,
      refundReference: refundReference,
      refundRateMicro: refundRateMicro,
      at: when,
    );
    if (expectedFinancialFingerprint == null ||
        preview.financialFingerprint != expectedFinancialFingerprint) {
      throw StateError('purchase_reviewed_basis_changed');
    }
    final original = store.get(
      PurchasePostingEngine.invoiceType,
      '$companyId:$invoiceId',
    )!;
    if (when.isBefore(DateTime.parse('${original['created_at']}')) ||
        when.isAfter(DateTime.now().toUtc())) {
      throw StateError('purchase_date_invalid');
    }
    final entry = JournalEntry(
      id: 'purchase-return:$companyId:$returnId',
      companyId: companyId,
      currency: preview.entry.currency,
      memo: 'مردود مشتريات $returnId على $invoiceId',
      lines: preview.entry.lines,
      bookedAt: when,
    );
    _journal(entry);
    final savedLines = <Map<String, dynamic>>[];
    for (final line in preview.lines) {
      final value = _integer(line['inventory_base_minor']);
      final quantity = _integer(line['quantity']);
      final move = StockMove(
        id: 'purchase-return:$companyId:$returnId:${line['product_id']}',
        companyId: companyId,
        warehouseId: '${line['warehouse_id']}',
        productId: '${line['product_id']}',
        kind: StockMoveKind.issue,
        quantity: quantity,
        unitCost: value ~/ quantity,
        totalCostMinor: value,
        currency: entry.currency,
        at: when,
      );
      _write(StockBook.type, move.id, {
        ...move.toJson(),
        'document_journal_id': entry.id,
        'source_stock_move_id': line['source_stock_move_id'],
        'posting_contract': PurchasePostingEngine.contract,
      });
      savedLines.add({...line, 'stock_move_id': move.id});
    }
    if (original['cash'] != true && preview.cashEvidence.isEmpty) {
      _write(
        PurchasePostingEngine.supplierLedgerType,
        'purchase-return:$companyId:$returnId',
        {
          'id': 'purchase-return:$companyId:$returnId',
          'company_id': companyId,
          'supplier_id': supplierId,
          'invoice_id': invoiceId,
          'return_id': returnId,
          'journal_id': entry.id,
          'account_code': original['payment_account'],
          'currency': currency,
          'debit': preview.total,
          'credit': 0,
          'base_debit': preview.totalBase,
          'base_credit': 0,
          'functional_currency': entry.currency,
          'at': when.toIso8601String(),
          'posting_contract': PurchasePostingEngine.contract,
        },
      );
    }
    final row = <String, dynamic>{
      'id': returnId,
      'company_id': companyId,
      'invoice_id': invoiceId,
      'supplier_id': supplierId,
      'warehouse_id': warehouseId,
      'currency': currency,
      'functional_currency': entry.currency,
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
      'cash': original['cash'],
      'payment_account': original['payment_account'],
      'inventory_account': original['inventory_account'],
      'input_tax_account': original['input_tax_account'],
      'journal_id': entry.id,
      'lines': savedLines,
      'posting_contract': PurchasePostingEngine.contract,
      'request_hash': signature,
      'created_by': actor,
      'created_at': when.toIso8601String(),
      'status': 'posted',
    };
    _write(PurchasePostingEngine.returnType, key, row);
    if (preview.cashEvidence.isNotEmpty) {
      _recordReturnFinance(row, preview.cashEvidence, actor);
      final cashAfter = cashPositions(companyId);
      if (cashAfter['sequence'] !=
          (preview.cashEvidence['before'] as Map)['sequence'] + 1) {
        throw StateError('purchase_refund_atomic_reconciliation_required');
      }
      if (original['cash'] != true) supplierPosition(companyId, invoiceId);
    }
    _write('audit_event', 'purchase-return:$companyId:$returnId', {
      'action': 'local_purchase_return_posted',
      'actor_id': actor,
      'company_id': companyId,
      'document_id': returnId,
      'invoice_id': invoiceId,
      'journal_id': entry.id,
      'at': when.toIso8601String(),
    });
    final book = StockBook(store);
    book.reconcileInventory(
      companyId: companyId,
      currency: entry.currency,
      inventoryAccount: '${original['inventory_account']}',
    );
    for (final line in savedLines) {
      book.valuation(
        companyId: companyId,
        warehouseId: '${line['warehouse_id']}',
        productId: '${line['product_id']}',
        currency: entry.currency,
        inventoryAccount: '${original['inventory_account']}',
      );
    }
    return _saved(row, signature);
  });
}

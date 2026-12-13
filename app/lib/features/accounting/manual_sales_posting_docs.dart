part of 'manual_sales_posting.dart';

extension SalesInvoiceDocs on SalesPostingEngine {
  /// ترحيل فاتورة مبيعات يدوية محلياً: قيد وظيفي واحد + مخزون + دفتر عميل.
  /// لا يعتمد على الشبكة إطلاقاً؛ الإرسال للسيرفر مسار منفصل غير معترض.
  SalesPosting postInvoice({
    required String invoiceId,
    required String companyId,
    required String customerId,
    String? customerName,
    required String warehouseId,
    required String currency,
    required List<SalesLineInput> lines,
    int rateMicro = 1000000,
    bool cash = false,
    String? actor,
    DateTime? at,
  }) => store.database.transaction(() {
    if (invoiceId.isEmpty ||
        customerId.isEmpty ||
        warehouseId.isEmpty ||
        actor == null ||
        actor.isEmpty) {
      throw StateError('sales_identity_required');
    }
    final when = (at ?? DateTime.now()).toUtc();
    final quote = _quote(companyId, currency, rateMicro);
    final acc = accountsFor(companyId);
    final key = '$companyId:$invoiceId';
    final signature = _hash([
      'invoice', companyId, customerId, warehouseId, currency, rateMicro, cash,
      [for (final l in lines) l.toJson()],
    ]);
    final old = store.get(SalesPostingEngine.invoiceType, key);
    if (old != null) {
      if ('${old['request_hash']}' != signature) {
        throw StateError('sales_history_requires_review');
      }
      return _replay(old);
    }
    _validateLines(companyId, warehouseId, lines);
    final prepared = _prepare(
      companyId: companyId,
      warehouseId: warehouseId,
      lines: lines,
      quote: quote,
      acc: acc,
    );
    final entry = JournalEntry(
      id: 'msale:$companyId:$invoiceId',
      companyId: companyId,
      currency: quote['to_currency'] as String,
      memo: 'فاتورة مبيعات يدوية $invoiceId',
      bookedAt: when,
      lines: [
        JournalLine(
          account: cash ? _cashAccount(acc) : acc.receivable,
          debit: prepared.totalBase,
        ),
        if (prepared.netBase > 0)
          JournalLine(account: acc.revenue, credit: prepared.netBase),
        if (prepared.taxBase > 0)
          JournalLine(account: acc.outputTax, credit: prepared.taxBase),
        if (prepared.costBase > 0)
          JournalLine(account: acc.cogs, debit: prepared.costBase),
        if (prepared.costBase > 0)
          JournalLine(account: acc.inventory, credit: prepared.costBase),
      ],
    );
    _validateEntry(entry);
    _journal(entry);
    final savedLines = <Map<String, dynamic>>[];
    for (final snapshot in prepared.snapshots) {
      final move = StockMove(
        id: 'msale:$companyId:$invoiceId:${snapshot['product_id']}',
        companyId: companyId,
        warehouseId: snapshot['warehouse_id'] as String,
        productId: '${snapshot['product_id']}',
        kind: StockMoveKind.sale,
        quantity: snapshot['quantity'] as int,
        unitCost: snapshot['unit_cost_base'] as int,
        totalCostMinor: snapshot['cost_minor'] as int,
        currency: quote['to_currency'] as String,
        at: when,
      );
      _write(StockBook.type, move.id, {
        ...move.toJson(),
        'document_journal_id': entry.id,
        'posting_contract': SalesPostingEngine.contract,
      });
      savedLines.add({...snapshot, 'stock_move_id': move.id});
    }
    _write(SalesPostingEngine.invoiceType, key, {
      'id': key,
      'invoice_id': invoiceId,
      'invoice_number': invoiceId,
      'company_id': companyId,
      'customer_id': customerId,
      if (customerName != null && customerName.trim().isNotEmpty)
        'customer_name': customerName.trim(),
      'warehouse_id': warehouseId,
      'currency': currency,
      'rate_micro': rateMicro,
      'functional_currency': quote['to_currency'],
      'cash': cash,
      'status': 'posted',
      'immutable': true,
      'posting_contract': SalesPostingEngine.contract,
      'subtotal_minor': prepared.subtotal,
      'tax_minor': prepared.tax,
      'total_minor': prepared.total,
      'total_base_minor': prepared.totalBase,
      'booked_at': when.toIso8601String(),
      'request_hash': signature,
      'lines': savedLines,
      'entry': [
        for (final line in entry.lines)
          {'account': line.account, 'debit': line.debit, 'credit': line.credit},
      ],
    });
    if (!cash) {
      _write(SalesPostingEngine.customerLedgerType, 'msale:$key', {
        'id': 'msale:$key',
        'company_id': companyId,
        'customer_id': customerId,
        'invoice_id': invoiceId,
        'journal_id': entry.id,
        'debit': prepared.totalBase,
        'credit': 0,
        'currency': quote['to_currency'],
        'booked_at': when.toIso8601String(),
      });
    }
    return SalesPosting(
      invoiceId: invoiceId,
      entry: entry,
      subtotal: prepared.subtotal,
      tax: prepared.tax,
      total: prepared.total,
      totalBase: prepared.totalBase,
    );
  });

  /// مردود مبيعات مرتبط بفاتورة أصل مرحّلة: قيد عكسي متوازن بنسب الفاتورة،
  /// مع منع تجاوز المُرجَّع من أي فاتورة في السجل.
  SalesPosting postReturn({
    required String returnId,
    required String invoiceId,
    required String companyId,
    required List<SalesLineInput> lines,
    String? actor,
    DateTime? at,
  }) => store.database.transaction(() {
    if (returnId.isEmpty || actor == null || actor.isEmpty) {
      throw StateError('sales_identity_required');
    }
    final original = store.get(SalesPostingEngine.invoiceType, '$companyId:$invoiceId');
    if (original == null) throw StateError('sales_invoice_not_found');
    if (original['posting_contract'] != SalesPostingEngine.contract ||
        original['status'] != 'posted') {
      throw StateError('sales_history_requires_review');
    }
    if (lines.isEmpty || lines.length > 100) {
      throw StateError('sales_return_quantity_invalid');
    }
    final when = (at ?? DateTime.now()).toUtc();
    final base = '${original['functional_currency']}';
    final acc = accountsFor(companyId);
    final key = '$companyId:$returnId';
    final signature = _hash([
      'return', companyId, invoiceId,
      [for (final l in lines) l.toJson()],
    ]);
    final old = store.get(SalesPostingEngine.returnType, key);
    if (old != null) {
      if ('${old['request_hash']}' != signature) {
        throw StateError('sales_history_requires_review');
      }
      return _replay(old);
    }
    final originalLines = _rows(original['lines']);
    final used = _returnedByInvoice(companyId, invoiceId);
    final preparedLines = <Map<String, dynamic>>[];
    var netBase = 0, taxBase = 0, costBase = 0, total = 0;
    for (final requested in lines) {
      final matches = originalLines
          .where((l) => l['product_id'] == requested.productId)
          .toList();
      if (matches.length != 1 || requested.quantity <= 0) {
        throw StateError('sales_return_quantity_invalid');
      }
      final line = matches.single;
      final invoiced = _integer(line['quantity']);
      final before = used[requested.productId] ?? 0;
      if (before + requested.quantity > invoiced) {
        throw StateError('sales_return_exceeds_invoiced');
      }
      final net = _share(_integer(line['net_minor']), before, requested.quantity, invoiced);
      final tax = _share(_integer(line['tax_minor']), before, requested.quantity, invoiced);
      final netB = _share(_integer(line['net_base_minor']), before, requested.quantity, invoiced);
      final taxB = _share(_integer(line['tax_base_minor']), before, requested.quantity, invoiced);
      final costB = _share(_integer(line['cost_minor']), before, requested.quantity, invoiced);
      netBase += netB;
      taxBase += taxB;
      costBase += costB;
      total += _safe(BigInt.from(net) + BigInt.from(tax));
      preparedLines.add({
        'product_id': requested.productId,
        'quantity': requested.quantity,
        'unit_cost': _integer(line['unit_cost']),
        'tax_bp': _integer(line['tax_bp']),
        'net_minor': net,
        'tax_minor': tax,
        'net_base_minor': netB,
        'tax_base_minor': taxB,
        'cost_base_minor': costB,
        'warehouse_id': line['warehouse_id'],
      });
    }
    final totalBase = _safe(BigInt.from(netBase) + BigInt.from(taxBase));
    final entry = JournalEntry(
      id: 'msaler:$companyId:$returnId',
      companyId: companyId,
      currency: base,
      memo: 'مردود مبيعات $returnId على $invoiceId',
      bookedAt: when,
      lines: [
        if (netBase > 0)
          JournalLine(account: acc.salesReturns, debit: netBase),
        if (taxBase > 0) JournalLine(account: acc.outputTax, debit: taxBase),
        JournalLine(
          account: original['cash'] == true ? _cashAccount(acc) : acc.receivable,
          credit: totalBase,
        ),
        if (costBase > 0)
          JournalLine(account: acc.inventory, debit: costBase),
        if (costBase > 0) JournalLine(account: acc.cogs, credit: costBase),
      ],
    );
    _validateEntry(entry);
    _journal(entry);
    for (final line in preparedLines) {
      final quantity = line['quantity'] as int;
      final cost = line['cost_base_minor'] as int;
      final move = StockMove(
        id: 'msaler:$companyId:$returnId:${line['product_id']}',
        companyId: companyId,
        warehouseId: '${line['warehouse_id']}',
        productId: '${line['product_id']}',
        kind: StockMoveKind.returnIn,
        quantity: quantity,
        unitCost: quantity == 0 ? 0 : cost ~/ quantity,
        totalCostMinor: cost,
        currency: base,
        at: when,
      );
      _write(StockBook.type, move.id, {
        ...move.toJson(),
        'document_journal_id': entry.id,
        'posting_contract': SalesPostingEngine.contract,
      });
    }
    _write(SalesPostingEngine.returnType, key, {
      'id': key,
      'return_id': returnId,
      'invoice_id': invoiceId,
      'invoice_number': '${original['invoice_number']}',
      'company_id': companyId,
      'customer_id': '${original['customer_id']}',
      'customer_name': original['customer_name'],
      'cash': original['cash'],
      'currency': original['currency'],
      'functional_currency': base,
      'status': 'posted',
      'immutable': true,
      'posting_contract': SalesPostingEngine.contract,
      'total_minor': total,
      'total_base_minor': totalBase,
      'booked_at': when.toIso8601String(),
      'request_hash': signature,
      'lines': preparedLines,
      'entry': [
        for (final line in entry.lines)
          {'account': line.account, 'debit': line.debit, 'credit': line.credit},
      ],
    });
    if (original['cash'] != true) {
      _write(SalesPostingEngine.customerLedgerType, 'msaler:$key', {
        'id': 'msaler:$key',
        'company_id': companyId,
        'customer_id': '${original['customer_id']}',
        'invoice_id': invoiceId,
        'return_id': returnId,
        'journal_id': entry.id,
        'debit': 0,
        'credit': totalBase,
        'currency': base,
        'booked_at': when.toIso8601String(),
      });
    }
    return SalesPosting(
      invoiceId: returnId,
      entry: entry,
      subtotal: total,
      tax: 0,
      total: total,
      totalBase: totalBase,
    );
  });

  /// المتبقي القابل للإرجاع لكل صنف في فاتورة مرحّلة.
  Map<String, int> returnable(String companyId, String invoiceId) {
    final original = store.get(SalesPostingEngine.invoiceType, '$companyId:$invoiceId');
    if (original == null) throw StateError('sales_invoice_not_found');
    final used = _returnedByInvoice(companyId, invoiceId);
    return {
      for (final line in _rows(original['lines']))
        '${line['product_id']}': _integer(line['quantity']) -
            (used['${line['product_id']}'] ?? 0),
    };
  }

  /// البحث عن فاتورة مرحّلة برقمها (أو معرّفها) لسحب بنودها إلى المردود.
  SalesInvoiceView? invoiceView(String companyId, String query) {
    final wanted = query.trim();
    if (wanted.isEmpty) return null;
    final rows = store
        .list(SalesPostingEngine.invoiceType)
        .where((r) => r['company_id'] == companyId)
        .where(
          (r) =>
              r['status'] == 'posted' &&
              ('${r['invoice_number']}' == wanted ||
                  '${r['invoice_id']}' == wanted),
        )
        .toList();
    if (rows.isEmpty) return null;
    final row = rows.first;
    final used = _returnedByInvoice(companyId, '${row['invoice_id']}');
    return SalesInvoiceView(
      invoiceId: '${row['invoice_id']}',
      customerId: '${row['customer_id']}',
      customerName: row['customer_name']?.toString(),
      warehouseId: '${row['warehouse_id']}',
      currency: '${row['currency']}',
      cash: row['cash'] == true,
      lines: [
        for (final line in _rows(row['lines']))
          SalesInvoiceLineView(
            productId: '${line['product_id']}',
            invoiced: _integer(line['quantity']),
            remaining: _integer(line['quantity']) -
                (used['${line['product_id']}'] ?? 0),
            unitCost: _integer(line['unit_cost']),
            taxBp: _integer(line['tax_bp']),
          ),
      ],
    );
  }

  /// رصيد العميل من دفتر المبيعات اليدوي: مدين الفواتير ناقص مردوداتها.
  int customerBalance(String companyId, String customerId) {
    var balance = BigInt.zero;
    for (final row in store.list(SalesPostingEngine.customerLedgerType)) {
      if (row['company_id'] != companyId || row['customer_id'] != customerId) {
        continue;
      }
      balance +=
          BigInt.from(_integer(row['debit'])) -
          BigInt.from(_integer(row['credit']));
    }
    return _safe(balance).toInt();
  }

  Map<String, int> _returnedByInvoice(String companyId, String invoiceId) {
    final used = <String, int>{};
    for (final prior in store.list(SalesPostingEngine.returnType)) {
      if (prior['company_id'] != companyId ||
          prior['invoice_id'] != invoiceId) {
        continue;
      }
      if (prior['posting_contract'] != SalesPostingEngine.contract ||
          prior['status'] != 'posted') {
        throw StateError('sales_history_requires_review');
      }
      for (final line in _rows(prior['lines'])) {
        final id = '${line['product_id']}';
        used[id] = (used[id] ?? 0) + _integer(line['quantity']);
      }
    }
    return used;
  }

  _PreparedSale _prepare({
    required String companyId,
    required String warehouseId,
    required List<SalesLineInput> lines,
    required Map<String, dynamic> quote,
    required SalesAccounts acc,
  }) {
    final base = quote['to_currency'] as String;
    final book = StockBook(store);
    final snapshots = <Map<String, dynamic>>[];
    var subtotal = 0, tax = 0, total = 0, netBase = 0, taxBase = 0, costBase = 0;
    for (final line in lines) {
      final valuation = book.valuation(
        companyId: companyId,
        warehouseId: warehouseId,
        productId: line.productId,
        currency: base,
        inventoryAccount: acc.inventory,
      );
      final cost = valuation.costFor(line.quantity);
      final netB = _convert(line.net, quote);
      final taxB = _convert(line.tax, quote);
      subtotal += line.net;
      tax += line.tax;
      total += line.total;
      netBase += netB;
      taxBase += taxB;
      costBase += cost;
      snapshots.add({
        ...line.toJson(),
        'warehouse_id': warehouseId,
        'net_base_minor': netB,
        'tax_base_minor': taxB,
        'total_base_minor': netB + taxB,
        'unit_cost_base': valuation.displayUnitCost,
        'cost_minor': cost,
      });
    }
    return _PreparedSale(
      snapshots: snapshots,
      subtotal: subtotal,
      tax: tax,
      total: total,
      netBase: netBase,
      taxBase: taxBase,
      costBase: costBase,
      totalBase: _safe(BigInt.from(netBase) + BigInt.from(taxBase)),
    );
  }

  SalesPosting _replay(Map<String, dynamic> row) => SalesPosting(
    invoiceId: '${row['invoice_id'] ?? row['return_id']}',
    entry: JournalEntry(
      id: '${row['id']}',
      companyId: '${row['company_id']}',
      currency: '${row['functional_currency']}',
      memo: '${row['invoice_id'] ?? row['return_id']}',
      bookedAt: DateTime.parse('${row['booked_at']}'),
      lines: [
        for (final line in _rows(row['entry']))
          JournalLine(
            account: '${line['account']}',
            debit: _integer(line['debit']),
            credit: _integer(line['credit']),
          ),
      ],
    ),
    subtotal: _integer(row['subtotal_minor'] ?? row['total_minor']),
    tax: _integer(row['tax_minor'] ?? 0),
    total: _integer(row['total_minor']),
    totalBase: _integer(row['total_base_minor']),
  );
}

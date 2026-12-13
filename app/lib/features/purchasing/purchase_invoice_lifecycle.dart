part of 'purchase_invoice_screen.dart';

extension _PurchaseInvoiceLifecycle on _PurchaseInvoiceScreenState {
  void _resetInvoiceDraft() {
    _scopeGeneration++;
    for (final line in _lines) {
      line.dispose();
    }
    _lines
      ..clear()
      ..add(_LineDraft());
    _supplierId = null;
    _warehouseId = null;
    _currency = null;
    _paymentAccount = null;
    _refundAccount = null;
    _cash = false;
    _prefilled = false;
    _postingKey = null;
    _formSources = null;
    _formData = null;
    _reference.clear();
    _refundReference.clear();
    _rate.text = '1';
    _refundRate.text = '1';
  }

  Future<void> _prefillReturn() async {
    if (_prefilled) return;
    _prefilled = true;
    final String? companyId = ref.read(selectedCompanyProvider);
    if (companyId == null) return;
    final invoiceId = widget.returnAgainstInvoiceId;
    final generation = _scopeGeneration;
    final db = await ref.read(localDatabaseProvider.future);
    if (!mounted ||
        generation != _scopeGeneration ||
        widget.returnAgainstInvoiceId != invoiceId ||
        ref.read(selectedCompanyProvider) != companyId) {
      return;
    }
    final store = LocalEntityStore(db);
    final Map<String, dynamic>? invoice = _findInvoice(
      store,
      companyId,
      invoiceId!,
    );
    if (invoice == null ||
        !mounted ||
        ref.read(selectedCompanyProvider) != companyId) {
      return;
    }
    final currencyCode = invoice['currency']?.toString();
    final unit = store
        .list('currency')
        .where((r) => '${r['code'] ?? r['id']}' == currencyCode)
        .firstOrNull;
    if (unit == null) {
      _dialog('سجّل عملة الفاتورة ودقتها قبل إنشاء المردود.');
      return;
    }
    final digits = (unit['minor_unit'] as num?)?.toInt();
    if (digits == null || digits < 0 || digits > 4) {
      _dialog('دقة العملة غير مهيأة.');
      return;
    }
    final Map<String, int> invoiced = <String, int>{};
    for (final Map<String, dynamic> line in _asLines(invoice['lines'])) {
      final String p = line['product_id']?.toString() ?? '';
      invoiced[p] = (invoiced[p] ?? 0) + ((line['quantity'] as num).toInt());
    }
    for (final Map<String, dynamic> row in store.list(
      PurchasePostingEngine.returnType,
    )) {
      if (row['company_id'] != companyId ||
          row['invoice_id'] != widget.returnAgainstInvoiceId) {
        continue;
      }
      for (final Map<String, dynamic> line in _asLines(row['lines'])) {
        final String p = line['product_id']?.toString() ?? '';
        invoiced[p] = (invoiced[p] ?? 0) - ((line['quantity'] as num).toInt());
      }
    }
    _refreshState(() {
      for (final _LineDraft line in _lines) {
        line.dispose();
      }
      _lines.clear();
      for (final Map<String, dynamic> line in _asLines(invoice['lines'])) {
        final String p = line['product_id']?.toString() ?? '';
        final int left = invoiced[p] ?? 0;
        if (left <= 0) continue;
        final _LineDraft draft = _LineDraft();
        draft.productId = p;
        draft.qty.text = '$left';
        final int cost = (line['unit_cost'] as num?)?.toInt() ?? 0;
        draft.cost.text = FinancialNumbers.formatMinor(cost, digits);
        draft.taxBp.text = FinancialNumbers.formatMinor(
          (line['tax_bp'] as num?)?.toInt() ?? 0,
          2,
        );
        _lines.add(draft);
      }
      if (_lines.isEmpty) _lines.add(_LineDraft());
      _supplierId = invoice['supplier_id']?.toString();
      _warehouseId = invoice['warehouse_id']?.toString();
      _currency = invoice['currency']?.toString();
      _cash = invoice['cash'] == true;
      _paymentAccount = invoice['payment_account']?.toString();
      _rate.text = CurrencyRateValue(
        numerator: invoice['rate_micro'] as int,
        denominator: 1000000,
      ).display;
    });
  }
}

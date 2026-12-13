part of 'purchase_invoice_screen.dart';

extension _PurchaseInvoiceTotals on _PurchaseInvoiceScreenState {
  String _formatMoney(int minor, int digits) =>
      FinancialNumbers.formatMinor(minor, digits);

  Widget _totalsCard(
    PurchasePosting? preview,
    CurrencyUnit currency,
    int digits,
    AppStrings s,
    String? error,
  ) {
    final String code = currency.code;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: <Widget>[
            _row(
              'الإجمالي قبل الضريبة',
              _formatMoney(preview?.subtotal ?? 0, digits),
              code,
            ),
            _row('الضريبة', _formatMoney(preview?.tax ?? 0, digits), code),
            const Divider(),
            _row(
              'إجمالي الفاتورة',
              _formatMoney(preview?.total ?? 0, digits),
              code,
              bold: true,
            ),
            _row(
              'بعملة الأساس',
              preview == null
                  ? '—'
                  : _formatMoney(
                      preview.totalBase,
                      preview.exchange['to_minor_unit'] as int,
                    ),
              preview?.entry.currency ?? '—',
            ),
            if (preview != null) ...[
              _row(
                'فرق تكلفة المخزون',
                _formatMoney(
                  preview.adjustments['inventory_variance_minor'] as int? ?? 0,
                  preview.exchange['to_minor_unit'] as int,
                ),
                preview.entry.currency,
              ),
              _row(
                'فرق تحويل/تخصيص المكونات',
                _formatMoney(
                  preview.adjustments['rounding_minor'] as int? ?? 0,
                  preview.exchange['to_minor_unit'] as int,
                ),
                preview.entry.currency,
              ),
            ],
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _row(
    String label,
    String value,
    String currency, {
    bool bold = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(label)),
          Text(
            '$value $currency',
            style: TextStyle(
              fontWeight: bold ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  Widget _journalCard(
    PurchasePosting preview,
    dynamic store,
    String companyId,
    CurrencyUnit currency,
    AppStrings s,
  ) {
    final Map<String, String> names = <String, String>{};
    for (final Map<String, dynamic> r in (store.list(
      'ledger_account',
    ) as List).whereType<Map>().map((Map e) => e.cast<String, dynamic>())) {
      if (r['_company'] == companyId || r['company_id'] == companyId) {
        names[r['code'].toString()] = (r['name_ar'] ?? '').toString();
      }
    }
    Widget table(JournalLikeEntry entry, String label) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Text(label, style: Theme.of(context).textTheme.titleSmall),
          ),
          for (final JournalLine line in entry.lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: <Widget>[
                  Expanded(
                    flex: 3,
                    child: Text(
                      '${line.account} · ${names[line.account] ?? ''}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      line.debit == 0 ? '—' : '${line.debit}',
                      textAlign: TextAlign.end,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      line.credit == 0 ? '—' : '${line.credit}',
                      textAlign: TextAlign.end,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          Row(
            children: <Widget>[
              const Expanded(
                flex: 3,
                child: Text(
                  'الإجمالي',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                ),
              ),
              Expanded(
                child: Text(
                  '${entry.totalDebit}',
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  '${entry.totalCredit}',
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ],
      );
    }

    return Card(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                const Icon(Icons.menu_book_outlined, size: 18),
                const SizedBox(width: 6),
                Text(
                  'معاينة القيد قبل الترحيل',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ],
            ),
            Row(
              children: <Widget>[
                const Expanded(
                  flex: 3,
                  child: Text('الحساب', style: TextStyle(fontSize: 11)),
                ),
                const Expanded(
                  child: Text(
                    'مدين',
                    textAlign: TextAlign.end,
                    style: TextStyle(fontSize: 11),
                  ),
                ),
                const Expanded(
                  child: Text(
                    'دائن',
                    textAlign: TextAlign.end,
                    style: TextStyle(fontSize: 11),
                  ),
                ),
              ],
            ),
            table(
              _AsEntry(preview.entry),
              'القيد الوحيد — العملة الوظيفية (${preview.entry.currency})',
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit(
    String companyId,
    dynamic rawStore,
    List<PurchaseLineInput> inputs,
    String code,
    AppStrings s,
    String expectedFinancialFingerprint,
  ) async {
    if (_posting || !(_form.currentState?.validate() ?? false)) return;
    if (inputs.isEmpty || _supplierId == null || _warehouseId == null) {
      _dialog('أكمل المورد والمخزن والبنود الصالحة.');
      return;
    }
    if (!isReturn && _cash && _paymentAccount == null) {
      _dialog('اختر حساب الدفع النقدي');
      return;
    }
    final store = rawStore as LocalEntityStore;
    final actor = ref.read(sessionProvider).asData?.value?.id;
    final repository = ref.read(localPurchasePostingRepositoryProvider);
    if (actor == null || !repository.allowed(companyId, store, actor)) {
      _dialog('يلزم مستخدم محلي نشط وصلاحية مشتريات في الشركة الحالية.');
      return;
    }
    _postingKey ??=
        '${isReturn ? 'PR' : 'PI'}-${DateTime.now().microsecondsSinceEpoch}';
    final id = _postingKey!;
    final supplier = _supplierId!, warehouse = _warehouseId!;
    final rate = _rateMicro(), cash = _cash, payment = _paymentAccount;
    _refreshState(() => _posting = true);
    try {
      final posted = await repository.post(companyId, store, actor, () {
        final engine = PurchasePostingEngine(store);
        return isReturn
            ? engine.postReturn(
                linkedFinancialReturn: true,
                refundAccount: _refundAccount ?? '',
                refundReference: _refundReference.text,
                refundRateMicro: _refundRateMicro(),
                returnId: id,
                invoiceId: widget.returnAgainstInvoiceId!,
                companyId: companyId,
                supplierId: supplier,
                warehouseId: warehouse,
                currency: code,
                lines: inputs,
                rateMicro: rate,
                actor: actor,
                expectedFinancialFingerprint: expectedFinancialFingerprint,
              )
            : engine.postInvoice(
                invoiceId: id,
                companyId: companyId,
                supplierId: supplier,
                warehouseId: warehouse,
                currency: code,
                lines: inputs,
                rateMicro: rate,
                cash: cash,
                paymentAccount: payment,
                actor: actor,
                expectedFinancialFingerprint: expectedFinancialFingerprint,
              );
      }, financialReturn: isReturn);
      if (!mounted || !repository.allowed(companyId, store, actor)) return;
      ref.invalidate(purchaseOrdersProvider(companyId));
      ref.invalidate(
        purchaseOrderDetailProvider(
          '$companyId:${widget.returnAgainstInvoiceId ?? id}',
        ),
      );
      final engine = PurchasePostingEngine(store);
      _dialog(
        'تم الترحيل $id\n'
        'إجمالي المستند: ${posted.total} $code\n'
        'قيد واحد: مدين = دائن = ${posted.entry.totalDebit} ${posted.entry.currency}\n'
        'رصيد المورد ($code): ${engine.supplierBalance(companyId, supplier, currency: code)}',
        done: true,
      );
    } on StateError catch (error) {
      if (mounted) _dialog(_message(error.message));
    } catch (_) {
      if (mounted) {
        _dialog(
          'تعذر الترحيل بأمان. لم يُؤكد نجاح الحفظ؛ راجع المستند قبل إعادة المحاولة.',
        );
      }
    } finally {
      if (mounted) _refreshState(() => _posting = false);
    }
  }

  String _message(String code) {
    switch (code) {
      case 'purchase_local_company_required':
        return 'هذه الشاشة للترحيل المحلي فقط. استخدم مسار المشتريات السيرفري لشركة الخدمة.';
      case 'purchase_history_requires_review':
      case 'purchase_idempotency_or_history_conflict':
        return 'المستند أو حركته التاريخية غير مطابقين للعقد. يلزم مراجعة؛ لم تُعدّل البيانات القديمة.';
      case 'purchase_reviewed_basis_changed':
        return 'تغيّر سعر أو ربط حساب أو أساس تكلفة منذ المعاينة. أعد عرض المستند وراجعه قبل الترحيل؛ لم تُحفظ حركة جديدة.';
      case 'dedicated_cost_account_requires_configuration':
      case 'cost_accounts_must_be_distinct':
        return 'أكمل الربط الإداري لحسابات مخصصة قائمة لفروق التكلفة والتقريب في سياسة الشركة. لا تستخدم حساب FX أو حساباً ذا دور آخر.';
      case 'purchase_rounding_history_requires_review':
      case 'purchase_adjustment_basis_invalid':
        return 'توقف الترحيل: أساس فروق المستند أو الربط التاريخي غير مطابق. راجع المستند الأصلي دون تغييره.';
      case 'purchase_return_cost_variance_requires_configuration':
        return 'تكلفة إخراج المرتجع تختلف عن تكلفة المستند الأصلي. يلزم اعتماد حساب فروق التكلفة قبل الترحيل.';
      case 'purchase_return_original_scope_required':
        return 'يجب أن يطابق المردود مورد الفاتورة ومخزنها وعملتها وسعرها المثبت.';
      case 'stock_ledger_reconciliation_required':
      case 'stock_value_reconciliation_required':
        return 'توقفت العملية: قيمة المخزون لا تطابق الدفتر. راجع التاريخ دون حذفه أو تجاوز المطابقة.';
      case 'stock_opening_receipt_required':
        return 'يلزم إثبات افتتاح المخزون بمستند وقيد مطابقين؛ كمية البطاقة وحدها لا تكفي.';
      case 'approved_exchange_rate_required':
      case 'purchase_rate_not_approved':
      case 'purchase_rate_evidence_invalid':
        return 'يلزم سعر صرف مثبت ومعتمد في إعدادات الشركة. السعر اليدوي لا يستبدل الدليل.';
      case 'purchase_foreign_cash_position_required':
        return 'الدفع النقدي الأجنبي محجوب حتى ربط رصيد العملة الأجنبية وقيمتها الدفترية. استخدم المسار المعتمد؛ لا يُفترض سعر أو رصيد.';
      case 'purchase_functional_rate_must_be_one':
        return 'العملة الوظيفية تستخدم سعر صرف 1 فقط.';
      case 'purchase_functional_currency_required':
      case 'currency_precision_required':
        return 'أكمل العملة الوظيفية ودقة عملة الفاتورة من إعدادات الشركة.';
      case 'purchase_approved_supplier_required':
        return 'يلزم مورد معتمد ينتمي للشركة الحالية.';
      case 'purchase_account_requires_configuration':
      case 'purchase_supplier_account_invalid':
      case 'purchase_payment_account_invalid':
        return 'راجع الحساب التحليلي النشط وربط المورد/الدفع ودعمه للعملة الوظيفية.';
      case 'purchase_product_scope_invalid':
        return 'يجب أن ينتمي الصنف والمخزن إلى الشركة والمخزن المختارين.';
      case 'insufficient_valued_stock':
        return 'الكمية المتاحة ذات التكلفة المثبتة لا تكفي للمردود.';
      case 'purchase_line_invalid':
      case 'purchase_amount_out_of_range':
        return 'راجع الكمية والتكلفة والخصم والضريبة وحدود المبلغ. الصنف لا يتكرر في المستند.';

      case 'purchase_lines_required':
        return 'أضف بندًا واحدًا على الأقل';
      case 'purchase_total_invalid':
        return 'الإجمالي يجب أن يكون أكبر من صفر';
      case 'purchase_rate_invalid':
        return 'سعر الصرف غير صالح';
      case 'purchase_invoice_duplicate':
        return 'هذه الفاتورة مرحّلة مسبقًا';
      case 'purchase_invoice_not_found':
        return 'الفاتورة الأصلية غير موجودة';
      case 'purchase_return_duplicate':
        return 'هذا المردود مرحّل مسبقًا';
      case 'purchase_return_quantity_invalid':
        return 'الكمية المرتجعة غير صالحة';
      default:
        if (code.startsWith('purchase_return_exceeds_invoiced')) {
          return 'الكمية المرتجعة تتجاوز الكمية المفوترة';
        }
        return 'تعذر الترحيل: $code';
    }
  }

  void _dialog(String message, {bool done = false}) {
    showDialog<void>(
      context: context,
      builder: (BuildContext dialog) => AlertDialog(
        title: Text(done ? 'تم الترحيل' : 'تعذر الترحيل'),
        content: Text(message),
        actions: <Widget>[
          FilledButton(
            onPressed: () {
              Navigator.of(dialog).pop();
              if (done) Navigator.of(context).pop();
            },
            child: Text(done ? 'تم' : 'إغلاق'),
          ),
        ],
      ),
    );
  }
}

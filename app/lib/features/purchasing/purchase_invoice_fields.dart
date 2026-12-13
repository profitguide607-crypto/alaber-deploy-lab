part of 'purchase_invoice_screen.dart';

extension _PurchaseInvoiceFields on _PurchaseInvoiceScreenState {
  int _parseMoney(String text, int digits) {
    if (text.trim().isEmpty) return 0;
    try {
      return FinancialNumbers.parseMinor(text, digits);
    } on FormatException {
      return -1;
    }
  }

  int _refundRateMicro() {
    try {
      final rate = CurrencyRateValue.fromDecimal(
        FinancialNumbers.normalize(_refundRate.text),
      );
      final value =
          (BigInt.from(rate.numerator) * BigInt.from(1000000) +
              BigInt.from(rate.denominator) ~/ BigInt.two) ~/
          BigInt.from(rate.denominator);
      return value > BigInt.zero && value <= BigInt.from(9007199254740991)
          ? value.toInt()
          : 0;
    } on FormatException {
      return 0;
    }
  }

  Widget _headerCard(
    List<Map<String, dynamic>> partners,
    List<StoreWarehouse> warehouses,
    List<CurrencyUnit> currencies,
    AppStrings s,
    dynamic store,
    String companyId,
    PurchaseAccounts? accounts,
  ) {
    final List<Map<String, dynamic>> cashAccounts =
        (store.list('ledger_account') as List)
            .whereType<Map>()
            .map((Map e) => e.cast<String, dynamic>())
            .where(
              (Map<String, dynamic> row) =>
                  (row['_company'] == companyId ||
                      row['company_id'] == companyId) &&
                  (row['is_posting'] == 1 || row['is_posting'] == true) &&
                  (row['is_active'] == 1 || row['is_active'] == true) &&
                  <String>{
                    'cash_drawer',
                    'bank_1',
                    'bank_2',
                    'wallet_1',
                    'wallet_2',
                    'wallet_3',
                  }.contains(row['role']),
            )
            .toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (!isReturn &&
                !_posting &&
                ref
                    .read(localPurchasePostingRepositoryProvider)
                    .canManageSupplier(
                      companyId,
                      store as LocalEntityStore,
                      ref.read(sessionProvider).asData?.value?.id ?? '',
                    ))
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () => _addLocalSupplier(companyId, store),
                  icon: const Icon(Icons.person_add_alt_1),
                  label: const Text('تسجيل واعتماد مورد محلي'),
                ),
              ),
            _PurchaseChoiceField(
              label: s.supplier,
              value: _supplierId,
              choices: [
                for (final p in partners)
                  SearchChoice(
                    '${p['id']}',
                    '${p['name_ar'] ?? p['name'] ?? p['legal_name'] ?? p['display_name'] ?? p['id']}',
                  ),
              ],
              onChanged: isReturn
                  ? null
                  : (String? value) {
                      _refreshState(() {
                        _supplierId = value;
                        final Map<String, dynamic>? row = partners
                            .where(
                              (Map<String, dynamic> p) =>
                                  p['id'].toString() == value,
                            )
                            .firstOrNull;
                        final String? cur =
                            (row?['default_currency'] ?? row?['currency'])
                                ?.toString();
                        if (cur != null &&
                            currencies.any((CurrencyUnit c) => c.code == cur)) {
                          _currency = cur;
                        }
                      });
                    },
              validator: (value) => value == null ? 'اختر المورد' : null,
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: _PurchaseChoiceField(
                    label: 'المخزن',
                    value: _warehouseId,
                    choices: [
                      for (final w in warehouses)
                        SearchChoice(w.id, w.nameFor(s.isArabic)),
                    ],
                    onChanged: isReturn
                        ? null
                        : (String? value) =>
                              _refreshState(() => _warehouseId = value),
                    validator: (String? value) =>
                        value == null ? 'اختر المخزن' : null,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: CurrencyCodeField(
                    codes: currencies.map((c) => c.code),
                    value: _currency,
                    enabled: !isReturn,
                    label: 'العملة',
                    onChanged: (v) => _refreshState(() => _currency = v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _rate,
              readOnly: isReturn,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'سعر الصرف (1 ${_currency ?? ''} = ؟)',
                hintText: 'مثال: 1',
              ),
              onChanged: (_) => _refreshState(() {}),
              validator: (_) => _rateMicro() <= 0 ? 'سعر صرف غير صالح' : null,
            ),
            const SizedBox(height: 10),
            SegmentedButton<bool>(
              segments: const <ButtonSegment<bool>>[
                ButtonSegment<bool>(
                  value: false,
                  label: Text('آجل (على المورد)'),
                ),
                ButtonSegment<bool>(value: true, label: Text('نقدي')),
              ],
              selected: <bool>{_cash},
              onSelectionChanged: isReturn
                  ? null
                  : (Set<bool> value) =>
                        _refreshState(() => _cash = value.first),
            ),
            if (_cash) ...<Widget>[
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _paymentAccount,
                decoration: const InputDecoration(
                  labelText: 'حساب الدفع من دليل الحسابات',
                ),
                items: cashAccounts
                    .map(
                      (Map<String, dynamic> row) => DropdownMenuItem<String>(
                        value: row['code'].toString(),
                        child: Text('${row['code']} · ${row['name_ar'] ?? ''}'),
                      ),
                    )
                    .toList(),
                onChanged: isReturn
                    ? null
                    : (String? value) =>
                          _refreshState(() => _paymentAccount = value),
                validator: (String? value) =>
                    value == null ? 'اختر حساب الدفع' : null,
              ),
            ],
            const SizedBox(height: 10),
            TextFormField(
              controller: _reference,
              decoration: const InputDecoration(
                labelText: 'المرجع',
              ),
            ),
            if (isReturn) ...<Widget>[
              const SizedBox(height: 12),
              const Text('مردود مرتبط بفاتورة المشتريات الأصلية.'),
              DropdownButtonFormField<String>(
                initialValue: _refundAccount,
                decoration: const InputDecoration(
                  labelText: 'حساب استلام الاسترداد الفعلي',
                ),
                items: [
                  for (final row in cashAccounts)
                    DropdownMenuItem(
                      value: row['code'].toString(),
                      child: Text('${row['code']} · ${row['name_ar'] ?? ''}'),
                    ),
                ],
                onChanged: _posting
                    ? null
                    : (v) => _refreshState(() => _refundAccount = v),
              ),
              TextFormField(
                controller: _refundReference,
                decoration: const InputDecoration(
                  labelText: 'مرجع الاسترداد الفعلي المرتبط',
                ),
                onChanged: (_) => _refreshState(() {}),
              ),
              TextFormField(
                controller: _refundRate,
                decoration: const InputDecoration(
                  labelText: 'سعر صرف الاسترداد المعتمد',
                ),
                onChanged: (_) => _refreshState(() {}),
              ),
            ],
            if (accounts != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                'حسابات الترحيل: مخزون ${accounts.inventory} · '
                'ضريبة ${accounts.inputTax} · مورد ${accounts.supplierPayable}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _linesCard(
    String companyId,
    dynamic store,
    List<CurrencyUnit> currencies,
    int digits,
    AppStrings s,
  ) {
    final List<StoreProduct> products =
        (ref
            .watch(
              productsProvider(
                CatalogQuery(
                  companyId: companyId,
                  warehouseId: _warehouseId,
                  inStockOnly: false,
                ),
              ),
            )
            .asData
            ?.value) ??
        const <StoreProduct>[];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Text('البنود', style: Theme.of(context).textTheme.titleSmall),
                const Spacer(),
                TextButton.icon(
                  onPressed: () =>
                      _refreshState(() => _lines.add(_LineDraft())),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('بند'),
                ),
              ],
            ),
            for (int i = 0; i < _lines.length; i++) ...<Widget>[
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  border: Border.all(color: Theme.of(context).dividerColor),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: _PurchaseChoiceField(
                            label: 'الصنف',
                            value: _lines[i].productId,
                            choices: [
                              for (final p in products)
                                SearchChoice(
                                  p.id,
                                  '${p.sku} · ${p.nameFor(s.isArabic)}',
                                ),
                            ],
                            onChanged: (String? value) => _refreshState(() {
                              _lines[i].productId = value;
                              if (!isReturn) _lines[i].cost.clear();
                            }),
                          ),
                        ),
                        if (_lines.length > 1)
                          IconButton(
                            tooltip: 'حذف البند',
                            onPressed: () => _refreshState(() {
                              _lines.removeAt(i).dispose();
                            }),
                            icon: const Icon(Icons.delete_outline),
                          ),
                      ],
                    ),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: TextFormField(
                            controller: _lines[i].qty,
                            keyboardType: TextInputType.number,
                            inputFormatters: [FinancialInputFormatter()],
                            validator: (v) => (int.tryParse(v ?? '') ?? 0) <= 0
                                ? 'أدخل كمية صحيحة موجبة.'
                                : null,
                            decoration: InputDecoration(labelText: s.quantity),
                            onChanged: (_) => _refreshState(() {}),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            controller: _lines[i].cost,
                            readOnly: isReturn,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            inputFormatters: [
                              FinancialInputFormatter(decimals: digits),
                            ],
                            validator: (v) {
                              if (v == null || v.isEmpty) {
                                return 'أدخل التكلفة.';
                              }
                              try {
                                FinancialNumbers.parseMinor(v, digits);
                                return null;
                              } on FormatException {
                                return 'أدخل مبلغاً صحيحاً بدقة العملة.';
                              }
                            },
                            decoration: InputDecoration(labelText: s.unitCost),
                            onChanged: (_) => _refreshState(() {}),
                          ),
                        ),
                      ],
                    ),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: TextFormField(
                            controller: _lines[i].discountBp,
                            readOnly: isReturn,
                            inputFormatters: [
                              FinancialInputFormatter(decimals: 2),
                            ],
                            validator: (v) {
                              if (v == null || v.isEmpty) return null;
                              try {
                                return FinancialNumbers.parseMinor(v, 2) > 10000
                                    ? 'النسبة بين 0 و100.'
                                    : null;
                              } on FormatException {
                                return 'النسبة غير صحيحة.';
                              }
                            },
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'خصم %',
                            ),
                            onChanged: (_) => _refreshState(() {}),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            controller: _lines[i].taxBp,
                            readOnly: isReturn,
                            inputFormatters: [
                              FinancialInputFormatter(decimals: 2),
                            ],
                            validator: (v) {
                              if (v == null || v.isEmpty) return null;
                              try {
                                return FinancialNumbers.parseMinor(v, 2) > 10000
                                    ? 'النسبة بين 0 و100.'
                                    : null;
                              } on FormatException {
                                return 'النسبة غير صحيحة.';
                              }
                            },
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'ضريبة مدخلات %',
                              hintText: 'مثال: 15',
                            ),
                            onChanged: (_) => _refreshState(() {}),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The posting form uses its own company-scoped choices, rather than global
/// search results that may not be valid for the current document.
class _PurchaseChoiceField extends StatelessWidget {
  const _PurchaseChoiceField({
    required this.label,
    required this.value,
    required this.choices,
    required this.onChanged,
    this.validator,
  });
  final String label;
  final String? value;
  final List<SearchChoice> choices;
  final ValueChanged<String?>? onChanged;
  final FormFieldValidator<String>? validator;

  @override
  Widget build(BuildContext context) {
    final byId = {for (final choice in choices) choice.id: choice.label};
    final selected = byId.containsKey(value) ? value : null;
    return DropdownButtonFormField<String>(
      key: ValueKey((label, selected)),
      initialValue: selected,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final entry in byId.entries)
          DropdownMenuItem(
            value: entry.key,
            child: Text(entry.value, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: byId.isEmpty ? null : onChanged,
      validator: validator,
    );
  }
}

part of 'receipt_voucher_screen.dart';

class _VoucherDialog extends ConsumerStatefulWidget {
  const _VoucherDialog({
    required this.company,
    required this.accounts,
    required this.currencies,
    required this.store,
    required this.actor,
  });
  final String company;
  final List<Map<String, dynamic>> accounts;
  final List<Map<String, dynamic>> currencies;
  final LocalEntityStore store;
  final String actor;

  @override
  ConsumerState<_VoucherDialog> createState() => _VoucherDialogState();
}

class _VoucherDialogState extends ConsumerState<_VoucherDialog> {
  final _amount = TextEditingController();
  final _payer = TextEditingController();
  final _reference = TextEditingController();
  String? _role;
  // V2: نوع السند — نقدًا (صناديق فقط) أو شيك/تحويل (بنوك ومحافظ فقط)
  _VoucherKind _kind = _VoucherKind.cash;
  String? _collector;
  String? _currency;
  String _counterparty = ChartRole.customerCredits;
  String? _counterpartyCode;
  final _operationId = 'admin-${DateTime.now().toUtc().microsecondsSinceEpoch}';
  DateTime _date = DateTime.now();
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _role = '${widget.accounts.first['role']}';
    if (widget.currencies.isNotEmpty) {
      _currency =
          '${widget.currencies.firstWhere((c) => c['code'] == 'YER', orElse: () => widget.currencies.first)['code']}';
    }
    final defaults = ReceiptVoucherService(widget.store)
        .counterpartyAccounts(widget.company, _currency ?? '')
        .where((a) => a['role'] == _counterparty)
        .toList();
    if (defaults.length == 1) _counterpartyCode = '${defaults.single['code']}';
  }

  @override
  void dispose() {
    _amount.dispose();
    _payer.dispose();
    _reference.dispose();
    super.dispose();
  }

  int get _digits {
    for (final row in widget.currencies) {
      if ('${row['code']}' == _currency) {
        return (row['minor_unit'] as num?)?.toInt() ?? 2;
      }
    }
    return _currency == 'YER' ? 0 : 2;
  }

  // V2: نقدًا = الصناديق النقدية فقط؛ شيك/تحويل = البنوك والمحافظ فقط.
  bool _kindMatches(Map<String, dynamic> a) {
    final role = '${a['role']}';
    const cashRoles = <String>{ChartRole.cashDrawer, ChartRole.codCollection};
    const transferRoles = <String>{
      ChartRole.bank1,
      ChartRole.bank2,
      ChartRole.wallet1,
      ChartRole.wallet2,
      ChartRole.wallet3,
    };
    return _kind == _VoucherKind.cash
        ? cashRoles.contains(role)
        : transferRoles.contains(role);
  }

  @override
  Widget build(BuildContext context) {
    final collectors = widget.accounts
        .where((a) => AgentAccounts.collectorRoles.contains('${a['role']}'))
        .toList();
    return AlertDialog(
      title: const Text('سند قبض جديد'),
      content: ResponsiveDialogBody(
        child: ResponsiveFormGrid(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'سند إداري مستقل: لا يغيّر رصيد أي فاتورة. تحصيل الفاتورة يتم من نافذتها المرتبطة برقمها.',
            ),
            DropdownButtonFormField<String>(
              initialValue:
                  ReceiptVoucherService(widget.store)
                      .counterpartyAccounts(widget.company, _currency ?? '')
                      .any((a) => a['code'] == _counterpartyCode)
                  ? _counterpartyCode
                  : null,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'الحساب المقابل للسند الإداري',
              ),
              items: [
                for (final a in ReceiptVoucherService(
                  widget.store,
                ).counterpartyAccounts(widget.company, _currency ?? ''))
                  DropdownMenuItem(
                    value: '${a['code']}',
                    child: Text('${a['code']} · ${a['name_ar']}'),
                  ),
              ],
              onChanged: _busy
                  ? null
                  : (v) => setState(() {
                      _counterpartyCode = v;
                      _counterparty =
                          '${ReceiptVoucherService(widget.store).counterpartyAccounts(widget.company, _currency ?? '').singleWhere((a) => a['code'] == v)['role'] ?? ''}';
                    }),
            ),
            // V2: نوع السند يحدد وعاء القبض — نقدًا: الصناديق فقط،
            // شيك/تحويل: البنوك والمحافظ فقط. الحقل إلزامي دائماً.
            SegmentedButton<_VoucherKind>(
              segments: const [
                ButtonSegment(
                  value: _VoucherKind.cash,
                  label: Text('نقدًا'),
                  icon: Icon(Icons.payments_outlined, size: 18),
                ),
                ButtonSegment(
                  value: _VoucherKind.transfer,
                  label: Text('شيك أو تحويل'),
                  icon: Icon(Icons.account_balance_outlined, size: 18),
                ),
              ],
              selected: {_kind},
              onSelectionChanged: _busy
                  ? null
                  : (k) => setState(() {
                      _kind = k.first;
                      final allowed = widget.accounts
                          .where(_kindMatches)
                          .map((a) => '${a['role']}')
                          .toSet();
                      if (!allowed.contains(_role)) {
                        _role = allowed.isEmpty ? null : allowed.first;
                      }
                    }),
            ),
            DropdownButtonFormField<String>(
              initialValue: _role,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'الحساب المستلم'),
              items: <DropdownMenuItem<String>>[
                for (final account in widget.accounts.where(_kindMatches))
                  DropdownMenuItem<String>(
                    value: '${account['role']}',
                    child: Text('${account['name_ar'] ?? account['code']}'),
                  ),
              ],
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _role = value),
            ),
            if (collectors.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _collector,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'عهدة المحصل (اختياري)',
                ),
                items: <DropdownMenuItem<String>>[
                  const DropdownMenuItem<String>(
                    value: '',
                    child: Text('بدون عهدة'),
                  ),
                  for (final account in collectors)
                    DropdownMenuItem<String>(
                      value: '${account['role']}',
                      child: Text('${account['name_ar'] ?? account['code']}'),
                    ),
                ],
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _collector = value),
              ),
            ],
            const SizedBox(height: 12),
            CurrencyCodeField(
              codes: widget.currencies.map((row) => '${row['code']}'),
              value: _currency,
              enabled: !_busy,
              onChanged: (value) => setState(() {
                _currency = value;
                _counterparty = ChartRole.customerCredits;
                _amount.clear();
              }),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              enabled: !_busy,
              keyboardType: TextInputType.number,
              inputFormatters: <TextInputFormatter>[
                FinancialInputFormatter(decimals: _digits),
              ],
              decoration: InputDecoration(
                labelText: 'المبلغ ($_currency)',
                hintText: _digits == 0 ? 'مثال: 25000' : 'مثال: 250.50',
              ),
            ),
            const SizedBox(height: 12),
            SearchField(
              topic: 'customers',
              label: 'اسم الدافع',
              controller: _payer,
              enabled: !_busy,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _reference,
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: 'المرجع / رقم العملية',
                hintText: 'رقم الحوالة أو الإشعار',
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _busy ? null : _pickDate,
              icon: const Icon(Icons.event, size: 20),
              label: Text(
                'التاريخ: ${_date.toIso8601String().substring(0, 10)} ${_date.toIso8601String().substring(11, 16)}',
              ),
            ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('إلغاء'),
        ),
        FilledButton.icon(
          onPressed: _busy ? null : _save,
          icon: const Icon(Icons.save_outlined),
          label: const Text('ترحيل السند'),
        ),
      ],
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(
      () => _date = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _date.hour,
        _date.minute,
      ),
    );
  }

  Future<void> _save() async {
    final user = ref.read(sessionProvider).asData?.value;
    final companyRow = widget.store.get('company', widget.company);
    if (!PermissionPolicy.route(
          user,
          '/admin/receipt-vouchers',
          companyId: widget.company,
        ) ||
        ref.read(selectedCompanyProvider) != widget.company ||
        (companyRow?['local_only'] != true && companyRow?['local_only'] != 1)) {
      setState(() => _error = 'تسجيل السند متاح للشركة المحلية وللمخولين فقط.');
      return;
    }
    final raw = FinancialNumbers.normalize(_amount.text);
    if (_currency == null) {
      setState(() => _error = 'اختر عملة مسجلة أولاً');
      return;
    }
    if (raw.isEmpty) {
      setState(() => _error = 'أدخل المبلغ');
      return;
    }
    int amount;
    try {
      amount = FinancialNumbers.parseMinor(raw, _digits);
    } on FormatException {
      setState(() => _error = 'مبلغ غير صالح لهذه العملة');
      return;
    }
    if (!ReceiptVoucherService(widget.store)
        .counterpartyAccounts(widget.company, _currency!)
        .any((a) => a['code'] == _counterpartyCode)) {
      setState(() => _error = 'اختر حسابًا مقابلًا نشطًا يدعم عملة السند.');
      return;
    }
    if (amount <= 0) {
      setState(() => _error = 'المبلغ يجب أن يكون أكبر من صفر');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      ReceiptVoucherService(widget.store).post(
        company: widget.company,
        operationId: _operationId,
        amountMinor: amount,
        currency: _currency ?? 'YER',
        at: _date,
        actor: widget.actor,
        destinationRole: _role ?? 'cash_drawer',
        collectorRole: (_collector ?? '').isEmpty ? null : _collector,
        counterpartyRole: _counterparty,
        counterpartyAccountCode: _counterpartyCode,
        payerName: _payer.text,
        reference: _reference.text,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'تعذر ترحيل السند. تحقق من المبلغ وعملة الحساب والصلاحيات.';
        });
      }
    }
  }
}

enum _VoucherKind { cash, transfer }

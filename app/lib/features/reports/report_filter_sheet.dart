part of 'reports_hub_screen.dart';

class ReportFilterSheet extends StatefulWidget {
  const ReportFilterSheet({
    super.key,
    required this.companies,
    required this.units,
    required this.actor,
    required this.store,
    this.initial,
  });
  final List<StoreCompany> companies;
  final List<CurrencyUnit> units;
  final SessionUser actor;
  final LocalEntityStore store;
  final ReportFilter? initial;
  @override
  State<ReportFilterSheet> createState() => _ReportFilterSheetState();
}

class _ReportFilterSheetState extends State<ReportFilterSheet> {
  late String _company, _kind;
  String? _currency, _account;
  late DateTime _from, _to;
  final _query = TextEditingController();
  String? _error;
  @override
  void initState() {
    super.initState();
    final i = widget.initial;
    _company = widget.companies.any((c) => c.id == i?.company)
        ? i!.company
        : widget.companies.first.id;
    _kind = i?.kind ?? 'account-ledger';
    _currency =
        i?.currency ??
        widget.companies.firstWhere((c) => c.id == _company).currency;
    _account = i?.account;
    _from = i?.from ?? DateTime(DateTime.now().year, DateTime.now().month, 1);
    _to = i?.to ?? DateTime.now();
    _query.text = i?.query ?? '';
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final available = reportCatalog
        .where((d) => d.allowed(widget.actor, _company))
        .toList();
    if (!available.any((d) => d.id == _kind) && available.isNotEmpty) {
      _kind = available.first.id;
    }
    final codes = {
      ...widget.units.map((u) => u.code),
      ...widget.companies.map((c) => c.currency),
    };
    final accounts = widget.store
        .list('ledger_account')
        .where(
          (r) =>
              (r['_company'] ?? r['company_id']) == _company &&
              r['is_active'] != false &&
              r['is_active'] != 0,
        )
        .toList();
    if (!accounts.any((r) => '${r['code']}' == _account)) _account = null;
    final outline = OutlineInputBorder(
      borderRadius: BorderRadius.circular(13),
      borderSide: BorderSide(color: Theme.of(context).dividerColor),
    );
    InputDecoration deco(String label) => InputDecoration(
      labelText: label,
      border: outline,
      enabledBorder: outline,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    );
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 10,
        bottom: 16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .88,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  key: const ValueKey('report-filter-close'),
                  tooltip: 'إغلاق',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ),
              Text(
                'اختر الفلتر',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 20),
              if (widget.companies.length > 1) ...[
                DropdownButtonFormField<String>(
                  initialValue: _company,
                  decoration: deco('الشركة'),
                  isExpanded: true,
                  items: [
                    for (final c in widget.companies)
                      DropdownMenuItem(
                        value: c.id,
                        child: Text(c.nameFor(true)),
                      ),
                  ],
                  onChanged: (v) => setState(() {
                    if (v != null) {
                      _company = v;
                      _account = null;
                    }
                  }),
                ),
                const SizedBox(height: 14),
              ],
              DropdownButtonFormField<String>(
                key: ValueKey('report-currency-$_currency'),
                initialValue: _currency ?? '*',
                decoration: deco('العملة'),
                isExpanded: true,
                items: [
                  const DropdownMenuItem(
                    value: '*',
                    child: Text('كافة العملات — دون جمع'),
                  ),
                  for (final code in codes)
                    DropdownMenuItem(value: code, child: Text(code)),
                ],
                onChanged: (v) =>
                    setState(() => _currency = v == '*' ? null : v),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                key: ValueKey('report-kind-$_company-$_kind'),
                initialValue: available.isEmpty ? null : _kind,
                isExpanded: true,
                decoration: deco('نوع التقرير / الوحدة'),
                items: [
                  for (final d in available)
                    DropdownMenuItem(value: d.id, child: Text(d.title)),
                ],
                onChanged: (v) => setState(() => _kind = v ?? _kind),
              ),
              const SizedBox(height: 14),
              if (_kind == 'account-ledger') ...[
                DropdownButtonFormField<String>(
                  key: ValueKey('report-account-$_company-$_account'),
                  initialValue: _account,
                  isExpanded: true,
                  decoration: deco('الحساب — شجرة الحسابات'),
                  items: [
                    for (final a in accounts)
                      DropdownMenuItem(
                        value: '${a['code']}',
                        child: Text(
                          '${a['code']} · ${a['name_ar'] ?? a['name_en'] ?? ''}',
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _account = v),
                ),
                const SizedBox(height: 14),
              ],
              _date('من', _from, (v) => setState(() => _from = v), deco),
              const SizedBox(height: 14),
              _date('إلى', _to, (v) => setState(() => _to = v), deco),
              const SizedBox(height: 14),
              if (!_kind.startsWith('trial-') &&
                  !reportDefinition(_kind).financial &&
                  _kind != 'account-ledger') ...[
                TextField(
                  controller: _query,
                  decoration: deco('بحث داخل التقرير — اختياري'),
                ),
                const SizedBox(height: 14),
              ],
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton(
                  key: const ValueKey('report-filter-apply'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xff16466B),
                    foregroundColor: const Color(0xffD4AF37),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: available.isEmpty
                      ? null
                      : () {
                          if (_from.isAfter(_to) ||
                              (_kind == 'account-ledger' &&
                                  (_account == null || _currency == null)) ||
                              (reportDefinition(_kind).financial &&
                                  _currency == null)) {
                            setState(
                              () => _error = 'تحقق من الفترة، واختر الحساب وعملة واحدة للتقرير المالي.',
                            );
                            return;
                          }
                          Navigator.pop(
                            context,
                            ReportFilter(
                              company: _company,
                              kind: _kind,
                              currency: _currency,
                              account: _account,
                              from: DateTime.utc(
                                _from.year,
                                _from.month,
                                _from.day,
                              ),
                              to: DateTime.utc(_to.year, _to.month, _to.day),
                              query: _query.text,
                            ),
                          );
                        },
                  child: const Text(
                    'عرض',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _date(
    String label,
    DateTime d,
    ValueChanged<DateTime> change,
    InputDecoration Function(String) deco,
  ) => InkWell(
    onTap: () async {
      final value = await showDatePicker(
        context: context,
        initialDate: d,
        firstDate: DateTime(2000),
        lastDate: DateTime(2100),
      );
      if (mounted && value != null) change(value);
    },
    child: InputDecorator(
      decoration: deco(label)
          .copyWith(suffixIcon: const Icon(Icons.calendar_month_outlined)),
      child: Text(
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}',
      ),
    ),
  );
}

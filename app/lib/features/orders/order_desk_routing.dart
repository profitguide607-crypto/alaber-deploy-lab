part of 'order_desk_screens.dart';

extension _OrderDeskRouting on _OrderDeskScreenState {
  LocalEntityStore? get _store =>
      ref.read(localDatabaseProvider).asData?.value is LocalDatabase
      ? LocalEntityStore(ref.read(localDatabaseProvider).requireValue)
      : null;

  List<Map<String, dynamic>> _applyRoutingFilters(
    List<Map<String, dynamic>> rows,
  ) => rows.where((row) {
    if (_collectorFilter != null &&
        '${row[OrderRouting.collectorKey] ?? ''}' != _collectorFilter) {
      return false;
    }
    if (_driverFilter != null &&
        '${row[OrderRouting.driverKey] ?? ''}' != _driverFilter) {
      return false;
    }
    if (_cashFilter != null &&
        '${row[OrderRouting.cashKey] ?? ''}' != _cashFilter) {
      return false;
    }
    return true;
  }).toList();

  Widget _routingFilterBar(List<Map<String, dynamic>> rows) {
    final store = _store;
    final company = ref.read(selectedCompanyProvider);
    if (store == null || company == null) return const SizedBox.shrink();
    final collectors = OrderRouting.agentAccounts(store, company, 'collector_');
    final drivers = OrderRouting.agentAccounts(store, company, 'driver_');
    final cash = OrderRouting.cashAccounts(store, company);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      child: Row(
        children: <Widget>[
          _filterChip('المحصل', collectors, _collectorFilter, (value) {
            _refreshState(() => _collectorFilter = value);
          }),
          const SizedBox(width: 8),
          _filterChip('الموصل', drivers, _driverFilter, (value) {
            _refreshState(() => _driverFilter = value);
          }),
          const SizedBox(width: 8),
          _filterChip('حساب النقدية', cash, _cashFilter, (value) {
            _refreshState(() => _cashFilter = value);
          }),
        ],
      ),
    );
  }

  Widget _filterChip(
    String label,
    List<Map<String, dynamic>> accounts,
    String? selected,
    ValueChanged<String?> onSelected,
  ) {
    final current = accounts.where((a) => a['role'] == selected).firstOrNull;
    return PopupMenuButton<String>(
      tooltip: label,
      onSelected: (value) => onSelected(value.isEmpty ? null : value),
      itemBuilder: (_) => <PopupMenuEntry<String>>[
        const PopupMenuItem<String>(value: '', child: Text('الكل')),
        for (final account in accounts)
          PopupMenuItem<String>(
            value: '${account['role']}',
            child: Text('${account['name_ar'] ?? account['code']}'),
          ),
      ],
      child: Chip(
        avatar: const Icon(Icons.filter_alt_outlined, size: 18),
        label: Text(
          current == null
              ? '$label: الكل'
              : '$label: ${current['name_ar'] ?? current['code']}',
          style: const TextStyle(fontSize: 13),
        ),
      ),
    );
  }

  Widget _routingSummary(Map<String, dynamic> row) {
    final parts = <String>[
      if ('${row[OrderRouting.collectorKey] ?? ''}'.isNotEmpty)
        'المحصل: ${_roleName(row[OrderRouting.collectorKey])}',
      if ('${row[OrderRouting.driverKey] ?? ''}'.isNotEmpty)
        'الموصل: ${_roleName(row[OrderRouting.driverKey])}',
      if ('${row[OrderRouting.cashKey] ?? ''}'.isNotEmpty)
        'النقدية: ${_roleName(row[OrderRouting.cashKey])}',
    ];
    if (parts.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        parts.join('  •  '),
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }

  String _roleName(Object? role) {
    final company = ref.read(selectedCompanyProvider);
    final matches = _store
        ?.list('ledger_account')
        .where(
          (r) =>
              (r['_company'] ?? r['company_id']) == company &&
              r['role'] == role,
        )
        .toList();
    if (matches == null || matches.length != 1) return 'حساب غير مهيأ';
    return '${matches.single['name_ar'] ?? matches.single['code']}';
  }

  Widget _stampFooter(Map<String, dynamic> row) {
    final created = _stamp(row['created_at']);
    final history = (row['approval_history'] as List? ?? const <dynamic>[])
        .whereType<Map>()
        .toList();
    final approvals = history.where((h) => h['to'] == 'approved').toList();
    final approved = approvals.isEmpty ? '' : _stamp(approvals.last['at']);
    if (created.isEmpty && approved.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        <String>[
          if (created.isNotEmpty) 'أُنشئ: $created',
          if (approved.isNotEmpty) 'الموافقة: $approved',
        ].join('  •  '),
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: Theme.of(context).hintColor),
      ),
    );
  }

  static String _stamp(Object? iso) {
    final text = iso?.toString() ?? '';
    final date = DateTime.tryParse(text)?.toLocal();
    if (date == null) return '';
    final value = date.toIso8601String();
    return '${value.substring(0, 10)} ${value.substring(11, 16)}';
  }

  Widget _routingActions(LocalDatabase database, Map<String, dynamic> row) {
    final store = LocalEntityStore(database);
    final company = '${row['company_id'] ?? row['_company'] ?? ''}';
    final user = ref.read(sessionProvider).asData?.value;
    if (company.isEmpty ||
        user == null ||
        !user.isActive ||
        user.isGuest ||
        (!user.isWorkspaceOwner &&
            !user.hasPermissionFor(company, 'screen:order-management'))) {
      return const SizedBox.shrink();
    }
    final invoice = store.get('local_sales_invoice', '$company:${row['id']}');
    final held =
        OrderRouting.isHeld(invoice) || row[OrderRouting.holdKey] == true;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: <Widget>[
          CarrierAssignmentAction(
            company: company,
            orderId: '${row['id']}',
            status: '${row['status']}',
          ),
          if (invoice != null &&
              (store.get('company', company)?['local_only'] == true ||
                  store.get('company', company)?['local_only'] == 1))
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () async {
                      await showDialog<void>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('الضمان والمرتجعات'),
                          content: ResponsiveDialogBody(
                            child: SalesAftercarePanel(orderId: '${row['id']}'),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('إغلاق'),
                            ),
                          ],
                        ),
                      );
                      if (mounted) {
                        _refreshState(() {});
                      }
                    },
              icon: const Icon(Icons.assignment_return_outlined),
              label: const Text('الضمان والمرتجعات'),
            ),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _openRouting(row, company),
            icon: const Icon(Icons.alt_route, size: 20),
            label: const Text('توجيه التحصيل والتوصيل'),
          ),
          OutlinedButton.icon(
            onPressed: _busy || invoice == null
                ? null
                : () => _toggleHold(row, company, held),
            icon: Icon(
              held ? Icons.play_circle_outline : Icons.pause_circle_outline,
              size: 20,
            ),
            label: Text(held ? 'رفع تعليق الفاتورة' : 'تعليق الفاتورة'),
          ),
        ],
      ),
    );
  }

  Future<void> _openRouting(Map<String, dynamic> row, String company) async {
    final store = _store;
    if (store == null) return;
    final collectors = OrderRouting.agentAccounts(store, company, 'collector_');
    final drivers = OrderRouting.agentAccounts(store, company, 'driver_');
    final cash = OrderRouting.cashAccounts(store, company);
    String? collector = '${row[OrderRouting.collectorKey] ?? ''}';
    String? driver = '${row[OrderRouting.driverKey] ?? ''}';
    String? cashRole = '${row[OrderRouting.cashKey] ?? ''}';
    if (collector.isEmpty) collector = null;
    if (driver.isEmpty) driver = null;
    if (cashRole.isEmpty) cashRole = null;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('توجيه الطلب'),
        content: ResponsiveDialogBody(
          child: StatefulBuilder(
            builder: (context, setInner) => Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _picker(
                  'حساب المحصل',
                  collectors,
                  collector,
                  (value) => setInner(() => collector = value),
                ),
                const SizedBox(height: 12),
                _picker(
                  'حساب الموصل',
                  drivers,
                  driver,
                  (value) => setInner(() => driver = value),
                ),
                const SizedBox(height: 12),
                _picker(
                  'حساب النقدية المستلم',
                  cash,
                  cashRole,
                  (value) => setInner(() => cashRole = value),
                ),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حفظ التوجيه'),
          ),
        ],
      ),
    );
    if (saved != true || !mounted) return;
    _refreshState(() => _busy = true);
    try {
      await ref
          .read(localOrderWorkflowProvider)
          .updateRouting(
            '${row['id']}',
            collectorRole: collector,
            driverRole: driver,
            cashRole: cashRole,
          );
      _refreshState(() {});
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, 'تعذر حفظ التوجيه. تحقق من الصلاحيات ودليل الحسابات ووضع الشركة المحلي.',);
      }
    } finally {
      if (mounted) _refreshState(() => _busy = false);
    }
  }

  Widget _picker(
    String label,
    List<Map<String, dynamic>> accounts,
    String? value,
    ValueChanged<String?> change,
  ) => DropdownButtonFormField<String>(
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: <DropdownMenuItem<String>>[
      const DropdownMenuItem<String>(value: '', child: Text('بدون تعيين')),
      for (final account in accounts)
        DropdownMenuItem<String>(
          value: '${account['role']}',
          child: Text('${account['name_ar'] ?? account['code']}'),
        ),
    ],
    onChanged: change,
  );

  Future<void> _toggleHold(
    Map<String, dynamic> row,
    String company,
    bool held,
  ) async {
    final store = _store;
    if (store == null) return;
    _refreshState(() => _busy = true);
    try {
      await ref
          .read(localOrderWorkflowProvider)
          .setInvoiceHold(
            '${row['id']}',
            hold: !held,
            reason: held ? '' : 'بانتظار التحصيل',
          );
      _refreshState(() {});
      if (mounted) {
        showAutoSnack(context, held ? 'تم رفع تعليق الفاتورة' : 'تم تعليق الفاتورة');
      }
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, 'تعذر تغيير حالة التعليق.');
      }
    } finally {
      if (mounted) _refreshState(() => _busy = false);
    }
  }
}

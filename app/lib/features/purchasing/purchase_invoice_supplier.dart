part of 'purchase_invoice_screen.dart';

extension _PurchaseInvoiceSupplier on _PurchaseInvoiceScreenState {
  Future<void> _addLocalSupplier(String company, LocalEntityStore store) async {
    final actor = ref.read(sessionProvider).asData?.value?.id;
    final repository = ref.read(localPurchasePostingRepositoryProvider);
    if (actor == null || !repository.canManageSupplier(company, store, actor)) {
      return;
    }
    final accounts = store
        .list('ledger_account')
        .where(
          (r) =>
              (r['_company'] ?? r['company_id']) == company &&
              r['account_type'] == 'liability' &&
              (r['is_active'] == 1 || r['is_active'] == true) &&
              (r['is_posting'] == 1 || r['is_posting'] == true),
        )
        .toList();
    final name = TextEditingController();
    String? account;
    String? editingId;
    final form = GlobalKey<FormState>();
    final editing = store
        .list('supplier_partner')
        .where(
          (r) =>
              (r['_company'] ?? r['company_id']) == company &&
              r['partner_type'] == 'supplier' &&
              r['approval_status'] == 'approved',
        )
        .toList();
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (dialog, update) => AlertDialog(
          title: const Text('تسجيل مورد محلي واعتماده'),
          content: SizedBox(
            width: 420,
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'اعتماد إداري للشركة المحلية فقط. لا ينشئ معاملة شراء أو اعتماد مزود خارجي.',
                  ),
                  TextFormField(
                    controller: name,
                    maxLength: 160,
                    decoration: const InputDecoration(labelText: 'اسم المورد'),
                    validator: (v) =>
                        (v?.trim().length ?? 0) < 2 ? 'أدخل اسم المورد.' : null,
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: editingId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'تعديل مورد مسجّل (اختياري)',
                    ),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('مورد جديد')),
                      for (final row in editing)
                        DropdownMenuItem(
                          value: '${row['id']}',
                          child: Text(
                            '${row['display_name']}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) => update(() {
                      editingId = v;
                      final picked = editing.where(
                        (row) => '${row['id']}' == v,
                      );
                      if (picked.isNotEmpty) {
                        name.text = '${picked.first['display_name']}';
                        account = '${picked.first['payable_account_id']}';
                      } else {
                        name.clear();
                        account = null;
                      }
                    }),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: account,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'حساب المورد التحليلي',
                    ),
                    items: [
                      for (final row in accounts)
                        DropdownMenuItem(
                          value: '${row['code']}',
                          child: Text(
                            '${row['code']} · ${row['name_ar'] ?? ''}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) => update(() => account = v),
                    validator: (v) =>
                        v == null ? 'اختر حساب خصوم تحليلياً صالحاً.' : null,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                if (form.currentState?.validate() ?? false) {
                  Navigator.pop(dialog, {
                    'name': name.text.trim(),
                    'account': account!,
                    'edit': editingId ?? '',
                  });
                }
              },
              child: const Text('تسجيل واعتماد'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    if (result == null ||
        !mounted ||
        ref.read(selectedCompanyProvider) != company) {
      return;
    }
    _refreshState(() => _posting = true);
    try {
      String id;
      if ((result['edit'] ?? '').isNotEmpty) {
        id = await repository.updateSupplier(
          company,
          store,
          actor,
          result['edit']!,
          result['name']!,
          result['account']!,
        );
      } else {
        id = await repository.registerSupplier(
          company,
          store,
          actor,
          result['name']!,
          result['account']!,
        );
      }
      if (!mounted || ref.read(selectedCompanyProvider) != company) return;
      ref.invalidate(purchasingPartnersProvider(company));
      _refreshState(() => _supplierId = id);
    } catch (_) {
      if (mounted) {
        _dialog(
          'تعذر تسجيل المورد. راجع الصلاحيات والاسم وحساب المورد ودعمه للعملة.',
        );
      }
    } finally {
      if (mounted) _refreshState(() => _posting = false);
    }
  }
}

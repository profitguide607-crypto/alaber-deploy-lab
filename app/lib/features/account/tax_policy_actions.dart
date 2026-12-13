part of 'tax_policy_screen.dart';

extension _TaxPolicyActions on _TaxPolicyScreenState {
  Future<void> _save() => _run((company) async {
    final s = _settings!;
    await ref.read(commercialSettingsRepositoryProvider).saveTax(company, {
      'expectedRevision': s['revision'],
      'enabled': s['enabled'] == true,
      'displayMode': s['display_mode'],
      'priceMode': s['price_mode'],
      'roundingMode': 'half_up',
      'roundingScope': 'line',
      'documentScope': {
        'sales': s['enabled'] == true,
        'purchases': false,
        'payments': false,
        'income': false,
      },
      'taxTypes': (s['taxTypes'] as List? ?? [])
          .where((t) => ['sales', 'vat', 'gst'].contains(t))
          .toList(),
      'taxTreatments': ['standard', 'zero_rated', 'exempt', 'out_of_scope'],
      'effectiveFrom': _effective,
    });
  });
  Future<void> _add() async {
    final company = _company;
    if (_busy ||
        _review ||
        company == null ||
        !(_viewCurrent?.call() ?? false)) {
      return;
    }
    final generation = _generation;
    final current = pinMetadataContext(ref, company);
    final repository = ref.read(commercialSettingsRepositoryProvider);
    _update(() {
      _busy = true;
      _error = null;
    });
    try {
      final accounts = await ref
          .read(chartOfAccountsRepositoryProvider)
          .accounts(company);
      if (!mounted || !current() || !_current(company, generation)) return;
      final saved = await showSalesTaxRuleDialog(
        context,
        accounts,
        isCurrent: () => current() && _current(company, generation),
        onFailure: () {
          _review = true;
        },
        onSave: (draft) async {
          if (!current() || !_current(company, generation)) {
            throw StateError('sales_tax_draft_context_changed');
          }
          await repository.addSalesRule(company, draft);
        },
      );
      if (!mounted || !current() || !_current(company, generation)) return;
      if (saved == true) {
        await _load();
        if (mounted && current()) {
          showAutoSnack(context, 'تم التحقق من حفظ المسودة فقط؛ لم تُعتمد ولم تُفعّل الضريبة.',);
        }
      }
    } catch (_) {
      if (mounted && current()) {
        _update(
          () => _error =
              'تعذر تحميل الحسابات أو التحقق من حفظ المسودة؛ راجع المصدر.',
        );
      }
    } finally {
      if (mounted) _update(() => _busy = false);
    }
  }

  Future<void> _approve(Map<String, dynamic> rule) async {
    if (_busy ||
        _review ||
        _company == null ||
        !(_viewCurrent?.call() ?? false)) {
      return;
    }
    final current = pinMetadataContext(ref, _company!);
    _update(() => _busy = true);
    final reason = TextEditingController();
    final company = _company;
    final generation = _generation;
    bool? ok;
    try {
      ok = await showDialog<bool>(
        context: context,
        builder: (dialog) => MetadataControllerScope(
          controllers: [reason],
          child: AlertDialog(
            title: const Text('اعتماد ضريبة المبيعات'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${rule['code']} · ${rule['rate_bps'] == null ? 'بلا نسبة' : '${(rule['rate_bps'] as num) / 100}%'} · ${rule['effective_from']}',
                ),
                const Text(
                  'تصبح النسخة المعتمدة غير قابلة للتعديل. تغيير النسبة يكون بنسخة مؤرخة من الرمز نفسه.',
                ),
                TextField(
                  controller: reason,
                  maxLength: 500,
                  decoration: const InputDecoration(
                    labelText: 'سبب الاعتماد ومرجعه — 5 أحرف على الأقل',
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: () {
                  if (reason.text.trim().length >= 5) {
                    Navigator.pop(dialog, true);
                  }
                },
                child: const Text('اعتماد النسخة'),
              ),
            ],
          ),
        ),
      );
    } finally {
      if (mounted) _update(() => _busy = false);
    }
    final text = reason.text.trim();
    if (ok != true ||
        company == null ||
        !current() ||
        !_current(company, generation)) {
      return;
    }
    await _run(
      (id) => ref
          .read(commercialSettingsRepositoryProvider)
          .approveSalesRule(id, '${rule['id']}', text),
    );
  }
}

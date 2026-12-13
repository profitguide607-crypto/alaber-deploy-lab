import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routing/app_preferences.dart';
import '../../core/widgets/save_feedback.dart';
import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../accounting/local_cost_policy.dart';
import '../../core/session/session_providers.dart';
import 'commercial_settings_repository.dart';
import 'package:app/core/widgets/status_snack.dart';

/// Inline in the existing company profile. No duplicate route or chart template.
class CompanyPolicyPanel extends ConsumerStatefulWidget {
  const CompanyPolicyPanel({super.key, required this.company});
  final String company;
  @override
  ConsumerState<CompanyPolicyPanel> createState() => _CompanyPolicyPanelState();
}

class _CompanyPolicyPanelState extends ConsumerState<CompanyPolicyPanel> {
  Map<String, dynamic>? _policy;
  String? _start;
  String? _error;
  bool _busy = false;
  final _feedback = SaveFeedbackController();
  String _snapshot() => jsonEncode([_start, _costAccounts, _costReason.text]);
  void _edited() => _feedback.edit(_snapshot());
  bool _local = false;
  String _currency = '';
  final _costReason = TextEditingController();
  Map<String, String?> _costAccounts = {};
  List<Map<String, dynamic>> _accounts = [];

  @override
  void dispose() {
    _feedback.dispose();
    _costReason.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant CompanyPolicyPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.company != widget.company) {
      _policy = null;
      _start = null;
      _accounts = [];
      _costAccounts = {};
      _costReason.clear();
      _local = false;
      Future.microtask(_load);
    }
  }

  @override
  void initState() {
    super.initState();
    _costReason.addListener(_edited);
    Future.microtask(_load);
  }

  Future<void> _load() async {
    final company = widget.company;
    final actor = ref.read(sessionProvider).asData?.value;
    try {
      final row = await ref
          .read(commercialSettingsRepositoryProvider)
          .policy(company);
      final db = await ref.read(localDatabaseProvider.future);
      if (!mounted ||
          widget.company != company ||
          ref.read(selectedCompanyProvider) != company ||
          !identical(actor, ref.read(sessionProvider).asData?.value)) {
        return;
      }
      final store = LocalEntityStore(db),
          c = LocalEntityStore(db).get('company', company);
      final local = c?['local_only'] == true || c?['local_only'] == 1;
      final currency = '${c?['functional_currency'] ?? c?['currency'] ?? ''}';
      final accounts = store
          .list('ledger_account')
          .where((a) => (a['_company'] ?? a['company_id']) == company)
          .toList();
      setState(() {
        _policy = row;
        _local = local;
        _currency = currency;
        _accounts = accounts;
        _costAccounts = {
          for (final key in LocalCostPolicy.purposes.keys)
            key: row[key] as String?,
        };
        _costReason.clear();
        _start = row['fiscal_starts_on'] as String?;
        _error = null;
      });
      if (!_feedback.busy) _feedback.load(_snapshot());
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'تعذر تحميل السياسة؛ راجع الصلاحية والاتصال.');
      }
    }
  }

  Future<void> _pick() async {
    final company = widget.company;
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(_start ?? '') ?? DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime(2199),
    );
    if (!mounted ||
        date == null ||
        company != widget.company ||
        ref.read(selectedCompanyProvider) != company) {
      return;
    }
    setState(() => _start = date.toIso8601String().substring(0, 10));
    _edited();
  }

  bool _editing = false;
  bool _savedOnce = false;

  Future<void> _save() async {
    if (_start == null || _policy == null || _busy || !_feedback.begin()) {
      return;
    }
    // السياسة تُحفظ مرة واحدة بداية النشاط؛ أي حفظ لاحق يتطلب وضع التعديل الصريح
    // ويُسجَّل في سجل المهام.
    if (_savedOnce && !_editing) {
      setState(() => _error = 'السياسة محفوظة مرة واحدة. اضغط «تعديل» قبل الحفظ ليُسجَّل التغيير في سجل المهام.');
      _feedback.fail();
      return;
    }
    final company = widget.company;
    final actor = ref.read(sessionProvider).asData?.value;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(commercialSettingsRepositoryProvider).savePolicy(
        widget.company,
        {
          'fiscalStartsOn': _start,
          'fiscalEndsOn': fiscalEndFor(_start!),
          'accountingBasis': 'accrual',
          'inventoryMethod': 'weighted_average',
          'expectedRevision': _policy!['revision'] ?? 0,
          if (_local) ..._costAccounts,
          if (_local) 'costMappingsReason': _costReason.text.trim(),
        },
      );
      if (!mounted) return;
      if (company != widget.company ||
          ref.read(selectedCompanyProvider) != company ||
          !identical(actor, ref.read(sessionProvider).asData?.value)) {
        _feedback.fail();
        return;
      }
      await _load();
      if (mounted) {
        if (_error != null) {
          _feedback.fail();
          return;
        }
        _feedback.succeed(persistedSnapshot: _snapshot());
        setState(() {
          _savedOnce = true;
          _editing = false;
        });
        showAutoSnack(context, 'حُفظت سياسة الشركة مرة واحدة؛ أي تعديل لاحق يُسجَّل في سجل المهام.',);
      }
    } catch (_) {
      if (mounted) {
        _feedback.fail();
        setState(
          () => _error = 'لم يعتمد الحفظ. راجع الصلاحية أو تغير النسخة أو قفل سنة مستخدمة.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _costPicker(String key) {
    final choices = _accounts
        .where(
          (a) => LocalCostPolicy.eligible(
            a,
            LocalCostPolicy.purposes[key]!,
            _currency,
          ),
        )
        .toList();
    final selected = _costAccounts[key];
    final valid = selected != null && choices.any((a) => a['id'] == selected);
    const labels = {
      'inventory_variance_account_id': 'حساب فرق تكلفة المخزون',
      'rounding_account_id': 'حساب فروق التقريب',
      'stock_adjustment_account_id': 'حساب تسويات الجرد',
    };
    return DropdownButtonFormField<String>(
      key: ValueKey('${widget.company}:$key:$selected'),
      initialValue: valid ? selected : '',
      isExpanded: true,
      decoration: InputDecoration(
        labelText: labels[key],
        helperText: selected != null && !valid
            ? 'الربط الحالي غير صالح للعملة أو الدور؛ راجعه صراحة.'
            : null,
      ),
      items: [
        const DropdownMenuItem(value: '', child: Text('غير مربوط')),
        for (final a in choices)
          DropdownMenuItem(
            value: '${a['id']}',
            child: Text(
              '${a['code']} · ${a['name_ar'] ?? a['name_en'] ?? ''}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: _busy
          ? null
          : (value) {
              setState(
                () => _costAccounts[key] = value == null || value.isEmpty
                    ? null
                    : value,
              );
              _edited();
            },
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider).asData?.value;
    if (ref.watch(selectedCompanyProvider) != widget.company ||
        user == null ||
        !user.hasPermissionFor(widget.company, 'companies:manage')) {
      return const SizedBox.shrink();
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'السياسة المحاسبية والسنة المالية',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const Text(
              'الدفاتر: أساس الاستحقاق · تقييم المخزون: المتوسط المرجح. التقارير النقدية لا تغير أساس الدفتر.',
            ),
            const Text(
              'حدد سنة مرجعية من 12 شهراً. النهاية محسوبة تلقائياً، ولا يُغيّر الإعداد مستندات أو فترات سابقة. تغير بداية سنة مستخدمة يتطلب إجراءً محاسبياً معتمداً.',
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('بداية السنة المرجعية'),
              subtitle: Text(_start ?? 'لم تُحدد بعد'),
              trailing: const Icon(Icons.calendar_month),
              onTap: _busy ? null : _pick,
            ),
            if (_start != null)
              Text('النهاية (شاملة): ${fiscalEndFor(_start!)}'),
            if (_local) ...[
              const Divider(),
              for (final key in LocalCostPolicy.purposes.keys) _costPicker(key),
              TextField(
                controller: _costReason,
                enabled: !_busy,
                maxLength: 1000,
                decoration: const InputDecoration(
                  labelText: 'سبب اعتماد أو تغيير الربط',
                  hintText: 'سبب واضح لا يقل عن 10 أحرف عند تغيير الحسابات',
                ),
              ),
            ],
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (_policy == null)
              TextButton(
                onPressed: _busy ? null : _load,
                child: const Text('إعادة تحميل السياسة'),
              ),
            Row(
              children: [
                Expanded(
                  child: SaveFeedbackButton(
                    controller: _feedback,
                    onSave: _save,
                    enabled: !_busy && _start != null && _policy != null
                        && (!_savedOnce || _editing),
                    label: 'حفظ سياسة الشركة',
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'تعديل (يُسجَّل الحفظ في سجل المهام)',
                  onPressed: _savedOnce && !_editing
                      ? () {
                          setState(() => _editing = true);
                          showAutoSnack(context, 'بدأ تعديل السياسة؛ الحفظ القادم يُسجَّل في سجل المهام.');
                        }
                      : null,
                  icon: const Icon(Icons.edit_outlined),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

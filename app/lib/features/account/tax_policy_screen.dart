import '../../core/widgets/header_tools.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../../core/database/local_database.dart';
import '../../core/widgets/metadata_context.dart';
import '../../core/widgets/awaited_metadata_dialog.dart';
import '../accounting/chart_of_accounts_repository.dart';
import 'commercial_settings_repository.dart';
import 'sales_tax_rule_dialog.dart';
import 'package:app/core/widgets/status_snack.dart';

part 'tax_policy_actions.dart';

/// Complete the existing tax route, limited to sales. No purchasing tax UI.
class TaxPolicyScreen extends ConsumerStatefulWidget {
  const TaxPolicyScreen({super.key});
  @override
  ConsumerState<TaxPolicyScreen> createState() => _TaxPolicyScreenState();
}

class _TaxPolicyScreenState extends ConsumerState<TaxPolicyScreen> {
  Map<String, dynamic>? _settings;
  List<Map<String, dynamic>> _rules = [];
  String? _error;
  bool _busy = false;
  bool _loading = true;
  bool _review = false;
  bool Function()? _viewCurrent;
  String? _company;
  int _generation = 0;
  String _effective = DateTime.now().toUtc().toIso8601String().substring(0, 10);
  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  void _update(VoidCallback work) {
    if (mounted) setState(work);
  }

  bool _current(String id, int generation) =>
      mounted &&
      _generation == generation &&
      (_viewCurrent?.call() ?? false) &&
      ref.read(selectedCompanyProvider) == id;
  Future<void> _load() async {
    final company = ref.read(selectedCompanyProvider);
    if (company == null) {
      ++_generation;
      if (mounted) {
        setState(() {
          _company = null;
          _settings = null;
          _rules = [];
          _viewCurrent = null;
          _loading = false;
          _error = 'اختر شركة أولاً';
        });
      }
      return;
    }
    final generation = ++_generation;
    _viewCurrent = pinMetadataContext(ref, company);
    if (mounted) {
      setState(() {
        _loading = true;
        _settings = null;
        _rules = [];
        _company = company;
        _error = null;
      });
    }
    try {
      final data = await ref
          .read(commercialSettingsRepositoryProvider)
          .tax(company);
      if (!_current(company, generation)) return;
      setState(() {
        _settings = Map<String, dynamic>.from(data['settings'] as Map);
        _rules = (data['rules'] as List)
            .map((r) => Map<String, dynamic>.from(r as Map))
            .where((r) => r['scope'] == 'sales' || r['scope'] == 'all')
            .toList();
        _effective = DateTime.now().toUtc().toIso8601String().substring(0, 10);
      });
    } catch (_) {
      if (_current(company, generation)) {
        setState(
          () => _error = 'تعذر تحميل سياسة مبيعات مركزية معتمدة. يتطلب المسار شركة خادمية واتصالاً مسموحاً وصلاحية مالية. الإعداد المحلي لا يتصل بالسيرفر؛ للشركة السيرفرية لا تتجاوز حظر الاستعادة.',
        );
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() {
          _loading = false;
          if (!(_viewCurrent?.call() ?? false)) {
            _settings = null;
            _rules = [];
            _error = 'سياق البيانات غير جاهز أو تغير؛ أعد التحميل دون تجاوز الأقفال.';
          }
        });
      }
    }
  }

  Future<void> _run(Future<void> Function(String) action) async {
    final company = _company;
    if (_busy ||
        _review ||
        !(_viewCurrent?.call() ?? false) ||
        company == null ||
        ref.read(selectedCompanyProvider) != company) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action(company);
      if (mounted && (_viewCurrent?.call() ?? false)) {
        await _load();
      }
    } catch (_) {
      if (mounted && (_viewCurrent?.call() ?? false)) {
        setState(() {
          _review = true;
          _error = 'لم يُعتمد الإجراء. راجع الصلاحيات وتاريخ السريان وحساب الضريبة وعدم تعارض القواعد، ثم أعد التحميل قبل المحاولة.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _invalidateView() {
    if (!mounted) return;
    if (_busy) {
      setState(() {
        ++_generation;
        _settings = null;
        _rules = [];
        _loading = false;
        _error =
            'تغير سياق الجلسة أو الشركة أو الاتصال؛ أعد تحميل الشاشة للمراجعة.';
        _review = true;
      });
    } else {
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(selectedCompanyProvider, (_, _) => _invalidateView());
    ref.listen(sessionProvider, (_, _) => _invalidateView());
    ref.listen(localDatabaseProvider, (_, _) => _invalidateView());
    ref.listen(networkSettingsProvider, (_, _) => _invalidateView());
    final s = _settings;
    return Scaffold(
      appBar: AppBar(
        title: const Text('إعدادات ضريبة المبيعات'),
        actions: [
          const HeaderTools(),
          IconButton(
            tooltip: 'إعادة تحميل',
            onPressed: _busy
                ? null
                : () {
                    _review = false;
                    _load();
                  },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'ضريبة المبيعات فقط. لا دولة أو نسبة مفترضة. الإخفاء من الفاتورة لا يلغي حساب الضريبة أو ترحيلها. تبقى إعدادات وقيم المستندات المعتمدة محفوظة تاريخياً.',
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                if (s != null) ...[
                  SwitchListTile(
                    title: const Text('تفعيل ضريبة المبيعات'),
                    value: s['enabled'] == true,
                    onChanged: _busy
                        ? null
                        : (v) => setState(() => s['enabled'] = v),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: '${s['price_mode'] ?? 'exclusive'}',
                    decoration: const InputDecoration(
                      labelText: 'معاملة السعر',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'exclusive',
                        child: Text('الضريبة مضافة إلى السعر'),
                      ),
                      DropdownMenuItem(
                        value: 'inclusive',
                        child: Text('الضريبة مشمولة في السعر'),
                      ),
                    ],
                    onChanged: _busy ? null : (v) => s['price_mode'] = v,
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: '${s['display_mode'] ?? 'none'}',
                    decoration: const InputDecoration(
                      labelText: 'عرض الضريبة في الفاتورة',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'none',
                        child: Text('إخفاء تفاصيل الضريبة'),
                      ),
                      DropdownMenuItem(
                        value: 'summary',
                        child: Text('ملخص الضريبة'),
                      ),
                      DropdownMenuItem(
                        value: 'line',
                        child: Text('تفصيل الضريبة على الأسطر'),
                      ),
                    ],
                    onChanged: _busy ? null : (v) => s['display_mode'] = v,
                  ),
                  for (final type in ['sales', 'vat', 'gst'])
                    CheckboxListTile(
                      title: Text(
                        {
                          'sales': 'ضريبة مبيعات',
                          'vat': 'قيمة مضافة على المبيعات',
                          'gst': 'سلع وخدمات على المبيعات',
                        }[type]!,
                      ),
                      value: (s['taxTypes'] as List? ?? []).contains(type),
                      onChanged: _busy
                          ? null
                          : (v) => setState(() {
                              final types = (s['taxTypes'] as List? ?? [])
                                  .toSet();
                              v == true ? types.add(type) : types.remove(type);
                              s['taxTypes'] = types.toList();
                            }),
                    ),
                  ListTile(
                    title: const Text('تاريخ سريان الإعدادات'),
                    subtitle: Text(_effective),
                    trailing: const Icon(Icons.event),
                    onTap: _busy
                        ? null
                        : () async {
                            final now = DateTime.now();
                            final date = await showDatePicker(
                              context: context,
                              initialDate: DateTime.parse(_effective),
                              firstDate: DateTime(now.year, now.month, now.day),
                              lastDate: DateTime(2199),
                            );
                            if (mounted && date != null) {
                              setState(
                                () => _effective = date
                                    .toIso8601String()
                                    .substring(0, 10),
                              );
                            }
                          },
                  ),
                  FilledButton(
                    onPressed: _busy || _review ? null : _save,
                    child: const Text('حفظ إعدادات المبيعات'),
                  ),
                  const Divider(),
                  OutlinedButton.icon(
                    onPressed: _busy || _review ? null : _add,
                    icon: const Icon(Icons.add),
                    label: const Text('إضافة مسودة نسبة وربط حساب'),
                  ),
                  for (final r in _rules)
                    ListTile(
                      title: Text('${r['code']} · ${r['name_ar']}'),
                      subtitle: Text(
                        '${r['ratePercent'] ?? '—'}% · ${r['effective_from']} · ${r['approval_status']}',
                      ),
                      trailing: r['approval_status'] == 'draft'
                          ? TextButton(
                              onPressed: _busy ? null : () => _approve(r),
                              child: const Text('مراجعة واعتماد'),
                            )
                          : const Icon(Icons.lock_outline),
                    ),
                  const Text(
                    'المراجعة: تفاصيل الضرائب محفوظة مع الفواتير، والخصومات والمرتجعات تعتمد لقطة الفاتورة الأصلية. تقارير الدفتر لا تعادل إقراراً ضريبياً قانونياً، وتطبق الشركات المحلية لقطات سياسة معتمدة دون إرسال بياناتها إلى السيرفر.',
                  ),
                ],
              ],
            ),
    );
  }
}

import '../../core/widgets/header_tools.dart';
import '../../core/printing/guarded_document_preview.dart';
import '../../core/printing/reference_print_style.dart';
import '../../core/widgets/currency_selector.dart';
import '../../core/database/local_database.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/localization/app_strings.dart';
import '../../core/session/session_providers.dart';
import '../catalog/catalog_repository.dart';
import '../orders/customer_statement_repository.dart';
import 'financial_reports_repository.dart';
import 'financial_report_results.dart';
import 'financial_report_export.dart';
import '../../core/routing/app_preferences.dart';
import 'report_strings.dart';
import 'package:app/core/widgets/status_snack.dart';

part 'financial_reports_screen_export.dart';
part 'financial_report_type_picker.dart';

class FinancialReportsScreen extends ConsumerStatefulWidget {
  const FinancialReportsScreen({super.key});
  @override
  ConsumerState<FinancialReportsScreen> createState() =>
      _FinancialReportsScreenState();
}

class _FinancialReportsScreenState
    extends ConsumerState<FinancialReportsScreen> {
  final Set<String> _companyIds = {};
  String _kind = 'trial-balance';
  String? _currency;
  String? _costCenterId;
  String? _customerId;
  late DateTime _from = DateTime(DateTime.now().year, DateTime.now().month, 1);
  late DateTime _to = DateTime.now();
  DateTime _asOf = DateTime.now();
  bool _defaultsSet = false;
  bool _loading = false;
  bool _exporting = false;
  FinancialExportFormat _exportFormat = FinancialExportFormat.csv;
  Map<String, dynamic>? _report;
  String? _error;
  int _requestGeneration = 0;
  Object? _reportActor, _reportDatabase;
  String? _reportView;

  String _viewKey(String currency) => [
    _kind,
    ([..._companyIds]..sort()).join(','),
    currency,
    _iso(_from),
    _iso(_to),
    _iso(_asOf),
    _costCenterId ?? '',
    _customerId ?? '',
  ].join('|');

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final user = ref.watch(sessionProvider).asData?.value;
    if (user == null || !user.hasPermissionInAnyCompany('reports:read')) {
      return Scaffold(
        appBar: AppBar(
          actions: const [HeaderTools()],
          title: Text(s.financialReports),
        ),
        body: Center(child: Text(s.permissionDenied)),
      );
    }
    final companies = ref.watch(financialReportCompaniesProvider);
    final currencies = ref.watch(currenciesProvider);
    final items = (companies.asData?.value ?? const <ReportCompany>[])
        .where((item) => user.hasPermissionFor(item.id, 'reports:read'))
        .toList();
    if (!_defaultsSet && items.isNotEmpty) {
      _defaultsSet = true;
      _companyIds.add(items.first.id);
      _currency = items.first.functionalCurrency;
    }
    final selectedCurrency =
        _currency ?? (currencies.asData?.value.firstOrNull?.code ?? '');
    final units = currencies.asData?.value ?? const <CurrencyUnit>[];
    final currencyUnit = units
        .where((item) => item.code == selectedCurrency)
        .firstOrNull;

    final visibleScope = _viewKey(selectedCurrency);
    if (!identical(_reportActor, user) ||
        !identical(
          _reportDatabase,
          ref.watch(localDatabaseProvider).asData?.value,
        ) ||
        _reportView != visibleScope) {
      _report =
          null; // Never render another actor's, company's or period's report.
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(s.financialReports),
        actions: [
          const HeaderTools(),
          if (user.hasPermissionInAnyCompany('companies:manage'))
            IconButton(
              tooltip: s.costCenterAdmin,
              onPressed: () => context.push('/admin/cost-centers'),
              icon: const Icon(Icons.account_tree_outlined),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            s.reportTranslationWarning,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          companies.when(
            loading: () => const LinearProgressIndicator(),
            error: (_, _) => TextButton(
              onPressed: () => ref.invalidate(financialReportCompaniesProvider),
              child: Text(s.retry),
            ),
            data: (_) => _companyPicker(items, s),
          ),
          const SizedBox(height: 12),
          _typePicker(s),
          const SizedBox(height: 12),
          if (_kind == 'sales-tax')
            Text(
              s.isArabic
                  ? 'مطابقة قراءة فقط بعملة الشركة وعلى مستوى الشركة كاملة. تعتمد تاريخ قيد الاعتراف، وتعرض القيود غير المصنفة والفروق دون إخفائها. ليست إقراراً ضريبياً نظامياً.'
                  : 'Read-only, company-wide reconciliation in functional currency at recognition journal date. Unclassified entries and differences remain visible. Not a statutory tax filing.',
            ),
          if (_pointInTime)
            _dateButton(
              s.asOfDate,
              _asOf,
              (value) => setState(() {
                _asOf = value;
                _report = null;
              }),
            )
          else
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                _dateButton(
                  s.fromDate,
                  _from,
                  (value) => setState(() {
                    _from = value;
                    _report = null;
                  }),
                ),
                _dateButton(
                  s.toDate,
                  _to,
                  (value) => setState(() {
                    _to = value;
                    _report = null;
                  }),
                ),
              ],
            ),
          const SizedBox(height: 12),
          if (units.isEmpty)
            const LinearProgressIndicator()
          else
            CurrencyCodeField(
              codes: units.map((u) => u.code),
              value: selectedCurrency,
              label: s.reportCurrency,
              onChanged: (value) => setState(() {
                _currency = value;
                _report = null;
              }),
            ),
          if (_companyIds.length == 1 && _kind != 'sales-tax') ...[
            const SizedBox(height: 12),
            _costCenterPicker(_companyIds.first, s),
            const SizedBox(height: 12),
            _customerPicker(_companyIds.first, s),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed:
                _loading ||
                    _companyIds.isEmpty ||
                    selectedCurrency.isEmpty ||
                    currencies.isLoading
                ? null
                : () => _load(selectedCurrency),
            icon: _loading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.assessment_outlined),
            label: Text(s.runReport),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            TextButton(
              onPressed: () => _load(selectedCurrency),
              child: Text(s.retry),
            ),
          ],
          if (_report != null) ...[
            const SizedBox(height: 16),
            FinancialReportResults(
              data: _report!,
              kind: _kind,
              currencyCode: selectedCurrency,
              currencyUnit: currencyUnit,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<FinancialExportFormat>(
              initialValue: _exportFormat,
              decoration: InputDecoration(
                labelText: s.isArabic ? 'صيغة التصدير' : 'Export format',
              ),
              items: [
                for (final format in FinancialExportFormat.values)
                  DropdownMenuItem(
                    value: format,
                    child: Text(format.name.toUpperCase()),
                  ),
              ],
              onChanged: _exporting
                  ? null
                  : (value) => setState(() {
                      if (value != null) _exportFormat = value;
                    }),
            ),
            OutlinedButton.icon(
              onPressed: _exporting ? null : () => _export(selectedCurrency),
              icon: _exporting
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download_outlined),
              label: Text(
                s.isArabic ? 'تصدير نسخة التقرير' : 'Export report snapshot',
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _companyPicker(List<ReportCompany> available, AppStrings s) {
    if (available.isEmpty) return Text(s.noReportCompanies);
    return ExpansionTile(
      title: Text('${s.reportCompanies} (${_companyIds.length})'),
      children: available
          .map(
            (company) => CheckboxListTile(
              value: _companyIds.contains(company.id),
              title: Text('${company.nameFor(s.isArabic)} · ${company.code}'),
              subtitle: Text(
                '${s.functionalCurrency}: ${company.functionalCurrency}',
              ),
              onChanged: (checked) => setState(() {
                if (checked == true) {
                  _companyIds.add(company.id);
                } else if (_companyIds.length > 1) {
                  _companyIds.remove(company.id);
                }
                _costCenterId = null;
                _customerId = null;
                _report = null;
              }),
            ),
          )
          .toList(),
    );
  }

  Widget _costCenterPicker(String companyId, AppStrings s) => ref
      .watch(financialCostCentersProvider(companyId))
      .when(
        loading: () => const LinearProgressIndicator(),
        error: (_, _) => Text(s.costCenterUnavailable),
        data: (centers) {
          if (centers.isEmpty) return const SizedBox.shrink();
          final valid = centers.any((center) => center['id'] == _costCenterId);
          return DropdownButtonFormField<String?>(
            initialValue: valid ? _costCenterId : null,
            decoration: InputDecoration(labelText: s.costCenter),
            items: [
              DropdownMenuItem<String?>(
                value: null,
                child: Text(s.allCostCenters),
              ),
              ...centers.map(
                (center) => DropdownMenuItem<String?>(
                  value: center['id'].toString(),
                  child: Text(
                    '${'　' * _centerDepth(center, centers)}${s.isArabic ? center['name_ar'] : center['name_en']} · ${center['code']}',
                  ),
                ),
              ),
            ],
            onChanged: (value) => setState(() {
              _costCenterId = value;
              _report = null;
            }),
          );
        },
      );

  Widget _customerPicker(String companyId, AppStrings s) {
    final query = (companyId: companyId, query: '');
    return ref
        .watch(statementCustomersProvider(query))
        .when(
          loading: () => const LinearProgressIndicator(),
          error: (_, _) => TextButton(
            onPressed: () => ref.invalidate(statementCustomersProvider(query)),
            child: Text(s.retry),
          ),
          data: (customers) {
            final valid = customers.any(
              (customer) => customer.id == _customerId,
            );
            return DropdownButtonFormField<String?>(
              initialValue: valid ? _customerId : null,
              decoration: InputDecoration(
                labelText: s.isArabic
                    ? 'العميل (اختياري)'
                    : 'Customer (optional)',
              ),
              items: [
                DropdownMenuItem<String?>(
                  value: null,
                  child: Text(s.isArabic ? 'كل العملاء' : 'All customers'),
                ),
                ...customers.map(
                  (customer) => DropdownMenuItem<String?>(
                    value: customer.id,
                    child: Text(
                      customer.name.isEmpty ? customer.id : customer.name,
                    ),
                  ),
                ),
              ],
              onChanged: (value) => setState(() {
                _customerId = value;
                _report = null;
              }),
            );
          },
        );
  }

  int _centerDepth(
    Map<String, dynamic> center,
    List<Map<String, dynamic>> all,
  ) {
    final byId = {for (final item in all) item['id'].toString(): item};
    var parent = center['parent_id']?.toString();
    var depth = 0;
    final visited = <String>{};
    while (parent != null && byId.containsKey(parent) && visited.add(parent)) {
      depth++;
      parent = byId[parent]?['parent_id']?.toString();
    }
    return depth.clamp(0, 8);
  }

  Widget _dateButton(
    String label,
    DateTime value,
    ValueChanged<DateTime> onChanged,
  ) => OutlinedButton.icon(
    onPressed: () async {
      final picked = await showDatePicker(
        context: context,
        initialDate: value,
        firstDate: DateTime(2000),
        lastDate: DateTime(2100),
      );
      if (picked != null) onChanged(picked);
    },
    icon: const Icon(Icons.calendar_today_outlined),
    label: Text('$label: ${_iso(value)}'),
  );

  Future<void> _load(String currency) async {
    if (!_pointInTime && _from.isAfter(_to)) {
      setState(() => _error = context.strings.reportDateOrder);
      return;
    }
    final generation = ++_requestGeneration;
    final view = _viewKey(currency);
    final actor = ref.read(sessionProvider).asData?.value;
    final db = ref.read(localDatabaseProvider).asData?.value;
    bool current() =>
        mounted &&
        generation == _requestGeneration &&
        view == _viewKey(_currency ?? currency) &&
        identical(actor, ref.read(sessionProvider).asData?.value) &&
        identical(db, ref.read(localDatabaseProvider).asData?.value);
    setState(() {
      _loading = true;
      _error = null;
      _report = null;
    });
    try {
      final result = await ref
          .read(financialReportsRepositoryProvider)
          .report(
            kind: _kind,
            companyIds: _companyIds.toList(),
            reportCurrency: currency,
            from: _iso(_from),
            to: _iso(_to),
            asOf: _iso(_asOf),
            costCenterId: _companyIds.length == 1 ? _costCenterId : null,
            customerId: _companyIds.length == 1 ? _customerId : null,
          );
      if (current()) {
        setState(() {
          _reportActor = actor;
          _reportDatabase = db;
          _reportView = view;
          _report = result;
          _loading = false;
        });
      }
    } catch (_) {
      if (current()) {
        setState(() {
          _error = context.strings.reportLoadError;
          _loading = false;
        });
      }
    } finally {
      if (mounted && generation == _requestGeneration && _loading) {
        setState(() => _loading = false);
      }
    }
  }

  String _iso(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}

extension on ReportCompany {
  String nameFor(bool arabic) => arabic ? nameAr : nameEn;
}

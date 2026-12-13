import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../../core/printing/guarded_document_preview.dart';
import '../../core/printing/document_output_port.dart';
import '../../core/printing/reference_print_style.dart';
import '../../core/printing/record_print_projection.dart';
import '../auth/auth_repository.dart';
import '../catalog/catalog_repository.dart';
import 'report_catalog.dart';
import 'report_dataset.dart';
import 'report_record_reader.dart';
import 'report_table_export.dart';
import 'financial_reports_repository.dart';
import 'financial_report_print.dart';
import 'package:app/core/widgets/status_snack.dart';

part 'reports_hub_actions.dart';
part 'report_filter_sheet.dart';

final _reportHubCompaniesProvider = Provider<List<StoreCompany>>((ref) {
  final user = ref.watch(sessionProvider).asData?.value;
  if (user?.isLocalOnly != true) {
    return ref.watch(companiesProvider).asData?.value ?? const [];
  }
  final rows = ref.watch(financialReportCompaniesProvider).asData?.value;
  return [
    for (final row in rows ?? const <ReportCompany>[])
      StoreCompany(
        id: row.id,
        nameAr: row.nameAr,
        nameEn: row.nameEn,
        currency: row.functionalCurrency,
      ),
  ];
});

class ReportFilter {
  const ReportFilter({
    required this.company,
    required this.kind,
    required this.from,
    required this.to,
    this.currency,
    this.account,
    this.query = '',
  });
  final String company, kind, query;
  final String? currency, account;
  final DateTime from, to;
  String get signature =>
      [company, kind, currency, account, from, to, query].join('|');
}

class ReportsHubScreen extends ConsumerStatefulWidget {
  const ReportsHubScreen({super.key});
  @override
  ConsumerState<ReportsHubScreen> createState() => _ReportsHubState();
}

class _ReportsHubState extends ConsumerState<ReportsHubScreen> {
  ReportFilter? _filter;
  ReportDataset? _data;
  Object? _actor, _database, _network;
  String? _selected;
  bool _initialPrompt = false, _loading = false, _exporting = false;
  int _generation = 0;
  String? _error;
  SessionUser? _freshActor() {
    final user = ref.read(sessionProvider).asData?.value;
    final db = ref.read(localDatabaseProvider).asData?.value;
    if (user == null || db == null || db.isClosed || db.isMaintenanceActive) {
      return null;
    }
    if (!user.isLocalOnly) return user;
    final saved = LocalEntityStore(db).get('session_user', user.id);
    return saved == null ? null : SessionUser.fromJson(saved);
  }

  bool _allowed(ReportFilter f) =>
      reportDefinition(f.kind).allowed(_freshActor(), f.company);
  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider).asData?.value;
    final db = ref.watch(localDatabaseProvider).asData?.value;
    ref.watch(networkSettingsProvider);
    final companies = ref.watch(_reportHubCompaniesProvider);
    final usable = companies
        .where((c) => user?.hasPermissionFor(c.id, 'reports:read') == true)
        .toList();
    final canEnter =
        user != null &&
        !user.isGuest &&
        user.isActive &&
        !user.mustChangePassword;
    final valid =
        canEnter &&
        _filter != null &&
        identical(user, _actor) &&
        identical(db, _database) &&
        identical(ref.read(networkSettingsProvider), _network) &&
        ref.read(selectedCompanyProvider) == _selected &&
        _allowed(_filter!);
    if (!valid) _data = null;
    if (canEnter && usable.isNotEmpty && !_initialPrompt) {
      _initialPrompt = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _choose();
      });
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('التقارير'),
        actions: [
          IconButton(
            key: const ValueKey('reports-filter'),
            tooltip: 'فلتر',
            onPressed: _loading || !canEnter ? null : _choose,
            icon: const Icon(Icons.filter_alt_outlined),
          ),
          IconButton(
            key: const ValueKey('reports-export'),
            tooltip: 'تصدير',
            onPressed: _data == null || _exporting ? null : _export,
            icon: const Icon(Icons.ios_share_outlined),
          ),
        ],
      ),
      body: !canEnter
          ? const Center(child: Text('سجل الدخول بصلاحية التقارير.'))
          : _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(14),
              children: [
                if (_filter != null)
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Chip(label: Text(reportDefinition(_filter!.kind).title)),
                      Chip(label: Text(_filter!.currency ?? 'كل العملات')),
                      Chip(
                        label: Text(
                          '${_iso(_filter!.from)} — ${_iso(_filter!.to)}',
                        ),
                      ),
                    ],
                  ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                if (_data == null && _error == null)
                  const Padding(
                    padding: EdgeInsets.all(40),
                    child: Text(
                      'لا نتائج للعرض.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                if (_data case final data?) ...[
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      '${data.company} · ${data.rows.length} سجل',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  if (data.rows.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'لا توجد بيانات مطابقة للفلاتر؛ لم تُنشأ بيانات بديلة.',
                      ),
                    ),
                  for (final row in data.rows)
                    Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final column in data.columns)
                              if ((row[column.key] ?? '').isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 3,
                                  ),
                                  child: Text(
                                    '${column.title}: ${row[column.key]}',
                                    style:
                                        column.key == 'amount' ||
                                            column.key == 'balance'
                                        ? TextStyle(
                                            fontWeight: FontWeight.bold,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .primary,
                                          )
                                        : null,
                                  ),
                                ),
                          ],
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      data.note,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  if (data.excludedUndated > 0)
                    Text('مستبعد لغياب التاريخ: ${data.excludedUndated}'),
                ],
              ],
            ),
    );
  }

  Future<void> _choose() async {
    final companies = ref.read(_reportHubCompaniesProvider);
    final actor = _freshActor();
    final usable = companies
        .where((c) => actor?.hasPermissionFor(c.id, 'reports:read') == true)
        .toList();
    if (usable.isEmpty) return;
    final units =
        ref.read(currenciesProvider).asData?.value ?? <CurrencyUnit>[];
    final db = ref.read(localDatabaseProvider).asData?.value;
    if (db == null) return;
    final result = await showModalBottomSheet<ReportFilter>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => ReportFilterSheet(
        companies: usable,
        units: units,
        actor: actor!,
        store: LocalEntityStore(db),
        initial: _filter,
      ),
    );
    if (!mounted || result == null) return;
    await _load(result);
  }

  void _update(VoidCallback action) => setState(action);
  String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

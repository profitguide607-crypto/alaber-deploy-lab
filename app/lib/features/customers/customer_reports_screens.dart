import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/routing/app_preferences.dart';
import 'customer_admin_engine.dart';
import '../reports/report_csv_exporter.dart';

/// تقارير العملاء والزوار: ثلاث شاشات (زوار / تجار / عملاء) تقرأ مباشرة
/// من CustomerAdminEngine — نفس قاعدة البيانات المحلية ونفس عزل الشركة.
/// visitors: سجل الزوار الزمني. merchants: التجار (kind=merchant).
/// customers: العملاء (kind != merchant).
class VisitorsReportScreen extends StatelessWidget {
  const VisitorsReportScreen({super.key});
  @override
  Widget build(BuildContext context) => const _CustomerReportScaffold(
        title: 'تقرير الزوار',
        scope: _Scope.visitors,
      );
}

class MerchantsReportScreen extends StatelessWidget {
  const MerchantsReportScreen({super.key});
  @override
  Widget build(BuildContext context) => const _CustomerReportScaffold(
        title: 'تقرير التجار',
        scope: _Scope.merchants,
      );
}

class CustomersReportScreen extends StatelessWidget {
  const CustomersReportScreen({super.key});
  @override
  Widget build(BuildContext context) => const _CustomerReportScaffold(
        title: 'تقرير العملاء',
        scope: _Scope.customers,
      );
}

enum _Scope { visitors, merchants, customers }

class _CustomerReportScaffold extends StatelessWidget {
  const _CustomerReportScaffold({required this.title, required this.scope});
  final String title;
  final _Scope scope;

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, _) {
        final dbAsync = ref.watch(localDatabaseProvider);
        final company = ref.watch(selectedCompanyProvider);
        return Scaffold(
          appBar: AppBar(title: Text(title)),
          body: dbAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => const Center(child: Text('تعذر فتح السجل المحلي.')),
            data: (database) => company == null
                ? const Center(child: Text('اختر شركة أولاً'))
                : _Body(
                    engine: CustomerAdminEngine(database),
                    companyId: company,
                    scope: scope,
                  ),
          ),
        );
      },
    );
  }
}

class _Body extends StatefulWidget {
  const _Body({required this.engine, required this.companyId, required this.scope});
  final CustomerAdminEngine engine;
  final String companyId;
  final _Scope scope;
  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  int _page = 0;
  static const int _pageSize = 50;
  // T9: فلاتر التقارير — من/إلى تاريخ ونوع العميل (تُطبق على الصفوف المعروضة).
  DateTime? _fromDate;
  DateTime? _toDate;
  String? _kindFilter; // null = الكل

  @override
  Widget build(BuildContext context) {
    if (widget.scope == _Scope.visitors) {
      final log = widget.engine.visitorLog(
        companyId: widget.companyId,
        page: _page,
        pageSize: _pageSize,
      );
      return _paged(
        context,
        total: log.total,
        count: log.rows.length,
        rows: [
          for (final r in log.rows)
            ListTile(
              leading: const Icon(Icons.history),
              title: Text('${r['action']}'),
              subtitle: Text('عميل: ${r['customer_id']}'),
              trailing: Text('${r['at'] ?? ''}'.substring(0, 16)),
            ),
        ],
        empty: 'لا توجد زيارات مسجلة بعد.',
      );
    }
    final kind = widget.scope == _Scope.merchants ? 'merchant' : null;
    final all = widget.engine.page(
      companyId: widget.companyId,
      page: _page,
      pageSize: _pageSize,
    );
    var rows = kind == null
        ? all.rows.where((r) => r['kind'] != 'merchant').toList()
        : all.rows.where((r) => r['kind'] == 'merchant').toList();
    // T9: تطبيق فلاتر النوع والتاريخ على الصفوف المعروضة (قراءة فقط).
    if (_kindFilter != null) {
      rows = rows.where((r) => '${r['tier'] ?? r['kind'] ?? ''}' == _kindFilter).toList();
    }
    bool dateOk(r) {
      final at = DateTime.tryParse('${r['submitted_at'] ?? r['at'] ?? ''}');
      if (at == null) return true;
      if (_fromDate != null && at.isBefore(_fromDate!)) return false;
      if (_toDate != null &&
          at.isAfter(_toDate!.add(const Duration(days: 1)))) {
        return false;
      }
      return true;
    }
    rows = rows.where(dateOk).toList();
    final report = widget.engine.report(widget.companyId);
    return Column(
      children: [
        Card(
          margin: const EdgeInsets.all(8),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 16,
                  children: [
                    Text('العدد: ${rows.length}'),
                    Text('الإجمالي: ${report['total']}'),
                    if (widget.scope == _Scope.customers)
                      Text('السقف الائتماني المعتمد: ${report['approved_credit_total']}'),
                  ],
                ),
                const SizedBox(height: 8),
                // T9: شريط الفلاتر + تصدير CSV (نفس أسلوب مُصدّر الكتالوج).
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _pickFrom,
                      icon: const Icon(Icons.date_range, size: 18),
                      label: Text(
                        _fromDate == null
                            ? 'من تاريخ'
                            : _fromDate!.toIso8601String().substring(0, 10),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _pickTo,
                      icon: const Icon(Icons.event, size: 18),
                      label: Text(
                        _toDate == null
                            ? 'إلى تاريخ'
                            : _toDate!.toIso8601String().substring(0, 10),
                      ),
                    ),
                    DropdownButton<String>(
                      value: _kindFilter,
                      hint: const Text('نوع العميل: الكل'),
                      items: const [
                        DropdownMenuItem(value: 'visitor', child: Text('زائر')),
                        DropdownMenuItem(value: 'cash', child: Text('نقدي')),
                        DropdownMenuItem(value: 'regular', child: Text('منتظم')),
                        DropdownMenuItem(value: 'vip', child: Text('مميز')),
                        DropdownMenuItem(value: 'merchant', child: Text('تاجر')),
                      ],
                      onChanged: (v) => setState(() { _kindFilter = v; _page = 0; }),
                    ),
                    IconButton(
                      tooltip: 'مسح الفلاتر',
                      icon: const Icon(Icons.filter_alt_off_outlined),
                      onPressed: () => setState(() {
                        _fromDate = null; _toDate = null; _kindFilter = null; _page = 0;
                      }),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () => _exportCsv(rows),
                      icon: const Icon(Icons.download_outlined, size: 18),
                      label: const Text('تصدير CSV'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: rows.isEmpty
              ? const Center(child: Text('لا توجد بيانات بعد.'))
              : ListView(
                  children: [
                    for (final r in rows)
                      ListTile(
                        leading: Icon(
                          widget.scope == _Scope.merchants
                              ? Icons.storefront
                              : Icons.person_outline,
                        ),
                        title: Text('${r['name']}'),
                        subtitle: Text(
                          '${r['phone']} · ${r['state']} · ${r['tier']}',
                        ),
                        trailing: widget.scope == _Scope.customers
                            ? Text('سقف: ${r['credit_limit'] ?? 0}')
                            : null,
                      ),
                  ],
                ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              onPressed: _page > 0 ? () => setState(() => _page--) : null,
              icon: const Icon(Icons.chevron_right),
            ),
            Text('صفحة ${_page + 1}'),
            IconButton(
              onPressed: all.hasMore ? () => setState(() => _page++) : null,
              icon: const Icon(Icons.chevron_left),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _pickFrom() async {
    final d = await showDatePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (d != null) setState(() { _fromDate = d; _page = 0; });
  }

  Future<void> _pickTo() async {
    final d = await showDatePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (d != null) setState(() { _toDate = d; _page = 0; });
  }

  Future<void> _exportCsv(List<Map<String, dynamic>> rows) async {
    String esc(Object? v) => '"${('${v ?? ''}').replaceAll('"', '""')}"';
    final csv = StringBuffer(
      'name,phone,state,tier,credit_limit,date\n',
    );
    for (final r in rows) {
      csv.write(
        '${esc(r['name'])},${esc(r['phone'])},${esc(r['state'])},'
        '${esc(r['tier'])},${esc(r['credit_limit'])},'
        '${esc(r['submitted_at'] ?? r['at'])}\n',
      );
    }
    await saveCsvReport('customer-report-${widget.scope.name}.csv', csv.toString());
  }

  Widget _paged(
    BuildContext context, {
    required int total,
    required int count,
    required List<Widget> rows,
    required String empty,
  }) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text('الإجمالي: $total'),
        ),
        Expanded(
          child: rows.isEmpty
              ? Center(child: Text(empty))
              : ListView(children: rows),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              onPressed: _page > 0 ? () => setState(() => _page--) : null,
              icon: const Icon(Icons.chevron_right),
            ),
            Text('صفحة ${_page + 1}'),
            IconButton(
              onPressed: count == _pageSize
                  ? () => setState(() => _page++)
                  : null,
              icon: const Icon(Icons.chevron_left),
            ),
          ],
        ),
      ],
    );
  }
}

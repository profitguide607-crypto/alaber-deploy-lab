import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../../features/reports/journal_reconciliation.dart';
import '../catalog/engine/catalog_stock.dart';
import '../reports/report_csv_exporter.dart';
import 'package:go_router/go_router.dart';

/// تقرير القيود اليدوية: يعرض القيود المرحّلة من شاشة القيد اليدوي
/// (معرّفاتها تبدأ بـ mj:) بنفس نمط سندات القبض/الصرف — قراءة فقط،
/// لأن القيود غير قابلة للتعديل (immutable_journal_requires_reversal).
class ManualJournalReportScreen extends ConsumerStatefulWidget {
  const ManualJournalReportScreen({super.key});
  @override
  ConsumerState<ManualJournalReportScreen> createState() =>
      _ManualJournalReportScreenState();
}

class _ManualJournalReportScreenState
    extends ConsumerState<ManualJournalReportScreen> {
  bool _busy = false;
  // R173: نفس فلسفة تقارير سندات القبض/الصرف — فلترة القيود قبل العرض
  // (بحث برقم القيد/البيان + رقاقة لكل عملة) بدل قائمة واحدة بلا فلترة.
  final _search = TextEditingController();
  String _query = '';
  String? _currencyFilter;

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(localDatabaseProvider);
    final company = ref.watch(selectedCompanyProvider);
    final session = ref.watch(sessionProvider).asData?.value;
    final allowed = session != null &&
        session.isActive &&
        !session.isGuest &&
        !session.mustChangePassword &&
        session.hasPermissionFor(company ?? '', 'accounting:read');
    return db.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => const Center(child: Text('تعذر فتح السجل المحلي.')),
      data: (database) => !allowed || company == null
          ? const Center(child: Text('ليس لديك صلاحية عرض التقارير.'))
          : _body(LocalEntityStore(database), company),
    );
  }

  /// R150: مطابقة أرصدة القيود المرحّلة (قراءة فقط عبر JournalLedgerReconcile)
  Map<String, dynamic>? _reconcile(LocalEntityStore store, String company) {
    final entries = store
        .list(StockBook.journalType)
        .where((r) => (r['company_id'] ?? r['_company']) == company)
        .where((r) => '${r['id']}'.startsWith('mj:'))
        .toList();
    if (entries.isEmpty) return null;
    final accounts = {
      for (final r in store.list('ledger_account').where(
            (r) =>
                (r['_company'] ?? r['company_id']) == company &&
                (r['is_posting'] == 1 || r['is_posting'] == true),
          ))
        '${r['code']}': r,
    };
    final currencies =
        entries.map((r) => '${r['currency']}').toSet();
    if (currencies.length != 1) return null;
    try {
      return JournalLedgerReconcile(
        entries,
        accounts,
      ).reconcile(currency: currencies.single);
    } on StateError {
      return null;
    }
  }

  Future<void> _exportCsv(
    LocalEntityStore store,
    String company,
    Map<String, dynamic> report,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final rows = (report['rows'] as List).cast<Map<String, dynamic>>();
      final totals = report['totals'] as Map<String, dynamic>;
      final csv = StringBuffer('الحساب,مدين,دائن,الرصيد\n');
      for (final r in rows) {
        csv.writeln(
          '${r['code']},${r['debitMinor']},${r['creditMinor']},${r['balanceMinor']}',
        );
      }
      csv.writeln(
        'الإجماليات,${totals['debitMinor']},${totals['creditMinor']},${totals['balanced'] ? 'متوازن' : 'غير متوازن'}',
      );
      await saveCsvReport('manual-journal-reconciliation.csv', csv.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _body(LocalEntityStore store, String company) {
    var rows = store
        .list(StockBook.journalType)
        .where((r) => (r['company_id'] ?? r['_company']) == company)
        .where((r) => '${r['id']}'.startsWith('mj:'))
        .toList()
      ..sort((a, b) => '${b['booked_at'] ?? ''}'.compareTo('${a['booked_at'] ?? ''}'));
    final currencies = rows.map((r) => '${r['currency']}').toSet().toList()..sort();
    if (_currencyFilter != null) {
      rows = rows.where((r) => '${r['currency']}' == _currencyFilter).toList();
    }
    if (_query.isNotEmpty) {
      final needle = _query.toLowerCase();
      rows = rows
          .where(
            (r) =>
                '${r['id']}'.toLowerCase().contains(needle) ||
                '${r['memo'] ?? ''}'.toLowerCase().contains(needle),
          )
          .toList();
    }
    if (rows.isEmpty) {
      return const Center(child: Text('لا توجد قيود يدوية بعد.'));
    }
    final reconcile = _reconcile(store, company);
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
      itemCount: rows.length + 2,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        if (index == 0) {
          return Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _search,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      labelText: 'بحث برقم القيد أو البيان',
                      suffixIcon: IconButton(
                        tooltip: 'تطبيق البحث',
                        onPressed: () =>
                            setState(() => _query = _search.text.trim()),
                        icon: const Icon(Icons.search),
                      ),
                    ),
                    onSubmitted: (value) =>
                        setState(() => _query = value.trim()),
                  ),
                  if (currencies.length > 1) ...<Widget>[
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: <Widget>[
                          ChoiceChip(
                            label: const Text('كل العملات'),
                            selected: _currencyFilter == null,
                            onSelected: (_) =>
                                setState(() => _currencyFilter = null),
                          ),
                          for (final currency in currencies) ...<Widget>[
                            const SizedBox(width: 8),
                            ChoiceChip(
                              label: Text(currency),
                              selected: _currencyFilter == currency,
                              onSelected: (_) =>
                                  setState(() => _currencyFilter = currency),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        }
        if (index == 1) {
          return Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'مطابقة أرصدة القيود المرحّلة',
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  if (reconcile == null)
                    Text(
                      'لا توجد مطابقة متاحة (قيود بعملات متعددة أو حساب غير تحليلي).',
                      style: Theme.of(context).textTheme.bodySmall,
                    )
                  else ...[
                    for (final r in (reconcile['rows'] as List)
                        .cast<Map<String, dynamic>>())
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text(
                          '${r['code']}: مدين ${r['debitMinor']} · دائن ${r['creditMinor']} · رصيد ${r['balanceMinor']}',
                        ),
                      ),
                    const SizedBox(height: 6),
                    Text(
                      'الإجماليات: مدين ${(reconcile['totals'] as Map)['debitMinor']} · دائن ${(reconcile['totals'] as Map)['creditMinor']} · ${(reconcile['totals'] as Map)['balanced'] ? 'متوازن' : 'غير متوازن'}',
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _exportCsv(store, company, reconcile),
                        icon: const Icon(Icons.download_outlined, size: 20),
                        label: const Text('تصدير CSV'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        }
        final row = rows[index - 1];
        final lines = (row['lines'] as List? ?? []).whereType<Map>().toList();
        return Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${row['id']}',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    Text(
                      '${row['currency']}',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    key: const Key('mj-view-0'),
                    // R163: «عرض» ينقل إلى المستند الأصلي (شاشة القيد اليدوي)
                    // — التعديل من داخل الشاشة الأصلية، لا من التقرير.
                    onPressed: () => context.push('/admin/manual-journal'),
                    icon: const Icon(Icons.visibility_outlined, size: 18),
                    label: const Text('عرض'),
                  ),
                ),
                const SizedBox(height: 4),
                Text('${row['booked_at'] ?? ''}'.split('.').first,
                    style: Theme.of(context).textTheme.bodySmall),
                // R163: تاريخ آخر تعديل مكتوب على سجل المستند (يُختَم داخل
                // معاملة المحرك) ويظهر هنا وفي سجل التدقيق معًا.
                if ('${row['last_modified_at'] ?? ''}'.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'آخر تعديل: ${'${row['last_modified_at']}'.split('.').first}'
                      ' · بواسطة ${row['last_modified_by_name'] ?? row['last_modified_by'] ?? '—'}',
                      key: const Key('mj-last-modified'),
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                if ('${row['memo'] ?? ''}'.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('${row['memo']}'),
                  ),
                const SizedBox(height: 8),
                Table(
                  border: TableBorder.all(color: Theme.of(context).dividerColor),
                  columnWidths: const {
                    0: FlexColumnWidth(3),
                    1: FlexColumnWidth(1),
                    2: FlexColumnWidth(1),
                  },
                  children: [
                    TableRow(children: [
                      Padding(padding: EdgeInsets.all(6), child: Text('الحساب')),
                      Padding(padding: EdgeInsets.all(6), child: Text('مدين')),
                      Padding(padding: EdgeInsets.all(6), child: Text('دائن')),
                    ]),
                    for (final line in lines)
                      TableRow(children: [
                        Padding(
                          padding: EdgeInsets.all(6),
                          child: Text('${line['account']}'),
                        ),
                        Padding(
                          padding: EdgeInsets.all(6),
                          child: Text('${line['debit'] ?? 0}'),
                        ),
                        Padding(
                          padding: EdgeInsets.all(6),
                          child: Text('${line['credit'] ?? 0}'),
                        ),
                      ]),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

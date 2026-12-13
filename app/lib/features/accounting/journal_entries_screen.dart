import '../../core/widgets/header_tools.dart';
import 'company_first_picker.dart';

import 'package:flutter/material.dart';

import '../../core/authorization/permission_policy.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../catalog/engine/catalog_engine_models.dart';
import '../../core/widgets/currency_selector.dart';
import 'receipt_voucher.dart';
import '../../core/printing/snapshot_document_action.dart';
import '../../core/printing/record_print_projection.dart';

/// القيود اليومية: كل قيد ببيانه المشتق تلقائياً من تفاصيل العملية
/// (فاتورة بيع، توصيل، تحصيل، تسوية)، مع فلتر نوع وتوازن ظاهر لكل قيد.
class JournalEntriesScreen extends ConsumerStatefulWidget {
  const JournalEntriesScreen({super.key});
  @override
  ConsumerState<JournalEntriesScreen> createState() =>
      _JournalEntriesScreenState();
}

class _JournalEntriesScreenState extends ConsumerState<JournalEntriesScreen> {
  String? _kind;
  String? _currency;

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(localDatabaseProvider);
    final company = ref.watch(selectedCompanyProvider);
    final session = ref.watch(sessionProvider).asData?.value;
    final allowed = PermissionPolicy.route(
      session,
      '/admin/journals',
      companyId: company,
    );
    return Scaffold(
      appBar: AppBar(
        actions: const [HeaderTools()],
        title: const Text('القيود اليومية'),
      ),
      body: !allowed
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('ليس لديك صلاحية عرض القيود.'),
              ),
            )
          : db.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => const Center(
                child: Text(
                  'تعذر فتح السجل المحلي. تحقق من الصلاحيات وأعد المحاولة.',
                ),
              ),
              data: (database) => company == null
                  ? const CompanyFirstPicker()
                  : _body(LocalEntityStore(database), company),
            ),
    );
  }

  Widget _body(LocalEntityStore store, String company) {
    final all = JournalReader.entries(store, company);
    final kinds = <String>{for (final e in all) JournalReader.kindOf(e)};
    final rows = all
        .where(
          (e) =>
              (_kind == null || JournalReader.kindOf(e) == _kind) &&
              (_currency == null || e['currency'] == _currency),
        )
        .toList();
    final balanced = rows.every((e) => e['total_debit'] == e['total_credit']);
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.all(12),
          child: CurrencyCodeField(
            codes: all.map((e) => '${e['currency']}'),
            value: _currency,
            label: 'عملة القيود',
            required: false,
            onChanged: (value) => setState(() => _currency = value),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
          child: Row(
            children: <Widget>[
              ChoiceChip(
                label: const Text('الكل'),
                selected: _kind == null,
                onSelected: (_) => setState(() => _kind = null),
              ),
              for (final kind in kinds) ...<Widget>[
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(JournalReader.kindLabels[kind] ?? kind),
                  selected: _kind == kind,
                  onSelected: (_) => setState(() => _kind = kind),
                ),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: <Widget>[
              Text('${rows.length} قيد'),
              const Spacer(),
              Text(
                balanced ? 'المدين = الدائن' : 'غير متوازن',
                style: TextStyle(
                  color: balanced
                      ? (Theme.of(context).brightness == Brightness.dark
                            ? const Color(0xFF86EFAC)
                            : const Color(0xFF166534))
                      : Theme.of(context).colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: rows.isEmpty
              ? const Center(child: Text('لا توجد قيود بعد.'))
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                  itemCount: rows.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) => _entry(context, rows[index]),
                ),
        ),
      ],
    );
  }

  Widget _entry(BuildContext context, Map<String, dynamic> entry) {
    final currency = '${entry['currency'] ?? 'YER'}';
    final total = (entry['total_debit'] as num?)?.toInt() ?? 0;
    final lines = (entry['lines'] as List? ?? const <dynamic>[])
        .whereType<Map>()
        .toList();
    return Card(
      margin: EdgeInsets.zero,
      child: ExpansionTile(
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        tilePadding: const EdgeInsets.symmetric(horizontal: 14),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        title: Text(
          JournalReader.describe(entry),
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        subtitle: Text(
          '${_stamp(entry['booked_at'])} · ${CatalogMoney2(total, currency).format()}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        children: <Widget>[
          if (ref.read(selectedCompanyProvider) case final String company)
            SnapshotDocumentAction(
              companyId: company,
              documentId: '${entry['id']}',
              label: 'معاينة القيد',
              canRead: (r) =>
                  r.read(selectedCompanyProvider) == company &&
                  PermissionPolicy.route(
                    r.read(sessionProvider).asData?.value,
                    '/admin/journals',
                    companyId: company,
                  ),
              snapshot: (r) => RecordPrintProjection(
                LocalEntityStore(r.read(localDatabaseProvider).requireValue),
                company,
              ).journal('${entry['id']}'),
            ),
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _accountName('${line['account']}'),
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 16,
                    runSpacing: 4,
                    children: [
                      Text(
                        'مدين ${CatalogMoney2((line['debit'] as num?)?.toInt() ?? 0, currency).format()}',
                      ),
                      Text(
                        'دائن ${CatalogMoney2((line['credit'] as num?)?.toInt() ?? 0, currency).format()}',
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _accountName(String code) {
    final company = ref.read(selectedCompanyProvider);
    final store = LocalEntityStore(
      ref.read(localDatabaseProvider).requireValue,
    );
    final rows = store
        .list('ledger_account')
        .where(
          (r) =>
              (r['_company'] ?? r['company_id']) == company &&
              '${r['code']}' == code,
        )
        .toList();
    return rows.length == 1
        ? '${rows.single['name_ar'] ?? code} · $code'
        : code;
  }

  static String _stamp(Object? iso) {
    final text = iso?.toString() ?? '';
    return text.length < 16
        ? text
        : '${text.substring(0, 10)} ${text.substring(11, 16)}';
  }
}

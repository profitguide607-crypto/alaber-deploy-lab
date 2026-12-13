import '../../core/widgets/header_tools.dart';
import 'company_first_picker.dart';

import '../../core/widgets/status_snack.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/authorization/permission_policy.dart';
import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'local_journal.dart';
import '../catalog/engine/catalog_stock.dart';
import 'local_sales_accounting.dart';
import 'manual_journal_report_screen.dart';

/// قيد يدوي إداري: مدين/دائن متوازن على حسابات تحليلية من دليل الحسابات،
/// بنفس آلية ترحيل سندات القبض/الصرف (LocalSalesAccounting.post) ولا يعدل
/// أي مستند تجاري. كل سطر حساب واحد فقط (مدين أو دائن).
class ManualJournalScreen extends ConsumerStatefulWidget {
  const ManualJournalScreen({super.key});
  @override
  ConsumerState<ManualJournalScreen> createState() =>
      _ManualJournalScreenState();
}

class _ManualJournalScreenState extends ConsumerState<ManualJournalScreen> {
  final List<_Line> _lines = [_Line(), _Line()];
  final TextEditingController _memo = TextEditingController();
  String? _currency;

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(localDatabaseProvider);
    final company = ref.watch(selectedCompanyProvider);
    final session = ref.watch(sessionProvider).asData?.value;
    final allowed = PermissionPolicy.route(
      session,
      '/admin/manual-journal',
      companyId: company,
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('قيد يدوي'),
        actions: const [HeaderTools()],
      ),
      // B4: تقرير القيود اليدوية المرحّلة — بنمط تقارير السندات
      endDrawer: const Drawer(
        child: SafeArea(child: ManualJournalReportScreen()),
      ),
      body: !allowed
          ? const Center(child: Text('ليس لديك صلاحية الترحيل اليدوي.'))
          : db.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) =>
                  const Center(child: Text('تعذر فتح السجل المحلي.')),
              data: (database) => company == null
                  ? const CompanyFirstPicker()
                  : _body(LocalEntityStore(database), company),
            ),
    );
  }

  Widget _body(LocalEntityStore store, String company) {
    final currencies = store.list('currency')
      ..sort(
        (a, b) =>
            '${a['code'] ?? a['id']}'.compareTo('${b['code'] ?? b['id']}'),
      );
    if (_currency == null && currencies.isNotEmpty) {
      _currency = '${currencies.first['code'] ?? currencies.first['id']}';
    }
    final accounts =
        store
            .list('ledger_account')
            .where(
              (r) =>
                  (r['_company'] ?? r['company_id']) == company &&
                  (r['is_posting'] == 1 || r['is_posting'] == true) &&
                  (r['is_active'] == 1 || r['is_active'] == true),
            )
            .toList()
          ..sort((a, b) => '${a['code']}'.compareTo('${b['code']}'));
    int debit = 0, credit = 0;
    for (final l in _lines) {
      debit += l.side == _Side.debit ? (int.tryParse(l.amount) ?? 0) : 0;
      credit += l.side == _Side.credit ? (int.tryParse(l.amount) ?? 0) : 0;
    }
    final balanced = debit == credit && debit > 0;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              SizedBox(
                width: 130,
                child: DropdownButtonFormField<String>(
                  initialValue: _currency,
                  decoration: const InputDecoration(
                    labelText: 'العملة',
                    isDense: true,
                  ),
                  items: [
                    for (final c in currencies)
                      DropdownMenuItem(
                        value: '${c['code'] ?? c['id']}',
                        child: Text('${c['code'] ?? c['id']}'),
                      ),
                  ],
                  onChanged: (v) => setState(() => _currency = v),
                ),
              ),
              const SizedBox(width: 16),
              Text('مدين: $debit'),
              const SizedBox(width: 16),
              Text('دائن: $credit'),
              const Spacer(),
              Text(
                balanced ? 'متوازن' : 'غير متوازن',
                style: TextStyle(
                  color: balanced
                      ? const Color(0xFF166534)
                      : Theme.of(context).colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            children: [
              for (var i = 0; i < _lines.length; i++)
                _lineCard(store, company, accounts, i),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() => _lines.add(_Line())),
                  icon: const Icon(Icons.add),
                  label: const Text('إضافة سطر'),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
          child: TextField(
            controller: _memo,
            decoration: const InputDecoration(
              labelText: 'بيان القيد (اختياري)',
              hintText: 'مثال: تسوية خصم مورّد — يُثبَّت في القيد',
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: balanced
                      ? () => _post(store, company, accounts)
                      : null,
                  child: const Text('ترحيل القيد'),
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                key: const Key('manual-journal-open-report'),
                onPressed: () => Scaffold.of(context).openEndDrawer(),
                icon: const Icon(Icons.receipt_long_outlined),
                label: const Text('تقرير القيود'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _lineCard(
    LocalEntityStore store,
    String company,
    List<Map<String, dynamic>> accounts,
    int i,
  ) {
    final l = _lines[i];
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          children: [
            // الحساب بسطر مستقل بعرض كامل ليظهر اسم الحساب كاملاً
            DropdownButtonFormField<String>(
              initialValue: l.account,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'الحساب'),
              items: [
                for (final a in accounts)
                  DropdownMenuItem(
                    value: '${a['code']}',
                    child: Text(
                      '${a['name_ar'] ?? a['code']} · ${a['code']}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => l.account = v),
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: TextEditingController(text: l.amount),
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'المبلغ'),
                    onChanged: (v) => l.amount = v,
                  ),
                ),
                const SizedBox(width: 8),
                // في القيد اليدوي اختيار مدين/دائن حر في كل سطر
                SegmentedButton<_Side>(
                  segments: const [
                    ButtonSegment(value: _Side.debit, label: Text('مدين')),
                    ButtonSegment(value: _Side.credit, label: Text('دائن')),
                  ],
                  selected: {l.side},
                  onSelectionChanged: (s) => setState(() => l.side = s.first),
                ),
                IconButton(
                  onPressed: _lines.length <= 2
                      ? null
                      : () => setState(() => _lines.removeAt(i)),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _post(
    LocalEntityStore store,
    String company,
    List<Map<String, dynamic>> accounts,
  ) async {
    ref.read(sessionProvider).asData?.value;
    final opId = 'mj-${DateTime.now().toUtc().microsecondsSinceEpoch}';
    final codes = {for (final a in accounts) '${a['code']}'};
    // ترقيم آلي قصير للقيود اليدوية: أرقام فقط (1، 2، 3…) لكل شركة،
    // مشتق من أعلى رقم محفوظ (max+1) — لا فجوات ولا إعادة ترقيم قديم.
    var lastJournalNumber = 0;
    for (final r in store.list(StockBook.journalType)) {
      if ((r['company_id'] ?? r['_company']) != company) continue;
      final text = '${r['entry_number'] ?? ''}';
      if (!RegExp(r'^\d+$').hasMatch(text)) continue;
      final n = int.tryParse(text);
      if (n != null && n > lastJournalNumber) lastJournalNumber = n;
    }
    try {
      final entry = JournalEntry(
        id: 'mj:$company:$opId',
        entryNumber: '${lastJournalNumber + 1}',
        companyId: company,
        currency: _currency ?? _currencyOf(store, company),
        memo: _memo.text.trim().isEmpty ? 'قيد يدوي إداري' : _memo.text.trim(),
        bookedAt: DateTime.now().toUtc(),
        lines: [
          for (final l in _lines)
            if ((int.tryParse(l.amount) ?? 0) > 0 &&
                l.account != null &&
                codes.contains(l.account))
              JournalLine(
                account: l.account!,
                debit: l.side == _Side.debit ? int.parse(l.amount) : 0,
                credit: l.side == _Side.credit ? int.parse(l.amount) : 0,
              ),
        ],
      );
      if (!entry.isBalanced) throw StateError('unbalanced_journal');
      LocalSalesAccounting(store).post(entry);
      if (mounted) {
        showStatusSnack(
          context,
          'رُحّل القيد رقم ${entry.entryNumber ?? entry.id}',
          status: snackStatusOf(
            'رُحّل القيد رقم ${entry.entryNumber ?? entry.id}',
          ),
        );
        setState(() {});
      }
    } on StateError catch (e) {
      if (mounted) {
        showStatusSnack(context, e.message, status: snackStatusOf(e.message));
      }
    }
  }

  String _currencyOf(LocalEntityStore store, String company) {
    final c = store.get('company', company)?['functional_currency'];
    return c == null ? 'YER' : '$c';
  }
}

enum _Side { debit, credit }

class _Line {
  String? account;
  _Side side = _Side.debit;
  String amount = '';
}

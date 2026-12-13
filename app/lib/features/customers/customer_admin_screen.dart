import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/widgets/header_tools.dart';
import 'customer_admin_engine.dart';

/// شاشة التحكم بالعملاء: طلبات التسجيل، الموافقة/الإلغاء، رفع المستوى،
/// السقوف الائتمانية، التقارير، الحسابات النشطة، وسجل الزوار بالوقت.
/// تعرض فقط ما يخص الشركة النشطة (عزل) وتُقسم الصفحات للتوسع لآلاف العملاء.
class CustomerAdminScreen extends ConsumerStatefulWidget {
  const CustomerAdminScreen({super.key});

  @override
  ConsumerState<CustomerAdminScreen> createState() => _CustomerAdminScreenState();
}

class _CustomerAdminScreenState extends ConsumerState<CustomerAdminScreen> {
  static const _stateTabs = ['pending', 'approved', 'rejected', null]; // null = الكل
  int _tab = 0;
  int _page = 0;
  static const _pageSize = 50;

  CustomerAdminEngine? _engine(LocalDatabase? db) =>
      db == null ? null : CustomerAdminEngine(db);

  void _showAddCustomerSheet(
    BuildContext context,
    CustomerAdminEngine engine,
    String company,
    bool arabic,
  ) {
    final name = TextEditingController();
    final phone = TextEditingController();
    String tier = 'visitor';
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 16,
          left: 16,
          right: 16,
          top: 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              arabic ? 'إضافة عميل جديد' : 'Add new customer',
              style: Theme.of(sheetContext).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: name,
              decoration: InputDecoration(
                labelText: arabic ? 'الاسم' : 'Name',
              ),
            ),
            TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: arabic ? 'الهاتف' : 'Phone',
              ),
            ),
            const SizedBox(height: 8),
            StatefulBuilder(
              builder: (context, setSheet) => DropdownButtonFormField<String>(
                value: tier,
                decoration: InputDecoration(
                  labelText: arabic ? 'التصنيف' : 'Tier',
                ),
                items: [
                  for (final t in CustomerAdminEngine.tiers)
                    DropdownMenuItem(value: t, child: Text(t)),
                ],
                onChanged: (v) => setSheet(() => tier = v ?? 'visitor'),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () {
                if (name.text.trim().isEmpty) return;
                engine.submitRegistration(
                  companyId: company,
                  name: name.text.trim(),
                  phone: phone.text.trim(),
                  kind: tier == 'visitor' ? 'cash' : tier,
                );
                Navigator.pop(sheetContext);
                setState(() {});
              },
              icon: const Icon(Icons.check),
              label: Text(arabic ? 'حفظ' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final company = ref.watch(selectedCompanyProvider);
    final dbAsync = ref.watch(localDatabaseProvider);
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final engine = _engine(dbAsync.asData?.value);
    if (company == null || engine == null) {
      return Scaffold(
        appBar: AppBar(title: Text(arabic ? 'العملاء والزوار' : 'Customers & visitors')),
        body: Center(
          child: company == null
              ? Text(arabic ? 'اختر الشركة لعرض ملفها' : 'Choose a company')
              : const CircularProgressIndicator(),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(arabic ? 'العملاء والزوار' : 'Customers & visitors'),
        actions: [
          IconButton(
            tooltip: arabic ? 'إضافة عميل' : 'Add customer',
            icon: const Icon(Icons.person_add_alt_1),
            onPressed: () => _showAddCustomerSheet(context, engine, company, arabic),
          ),
          const HeaderTools(),
        ],
      ),
      body: DefaultTabController(
        length: _stateTabs.length,
        child: Column(
          children: [
            _ReportHeader(engine: engine, companyId: company, arabic: arabic),
            TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              onTap: (i) => setState(() { _tab = i; _page = 0; }),
              tabs: [
                for (final s in _stateTabs)
                  Tab(text: switch (s) {
                    'pending' => arabic ? 'قيد الموافقة' : 'Pending',
                    'approved' => arabic ? 'العملاء النشطون' : 'Active',
                    'rejected' => arabic ? 'المرفوضون' : 'Rejected',
                    _ => arabic ? 'الكل' : 'All',
                  }),
              ],
            ),
            Expanded(child: _CustomerList(
              engine: engine,
              companyId: company,
              state: _stateTabs[_tab],
              page: _page,
              pageSize: _pageSize,
              arabic: arabic,
              onChanged: () => setState(() {}),
              onPage: (p) => setState(() => _page = p),
            )),
          ],
        ),
      ),    );
  }
}

class _ReportHeader extends StatelessWidget {
  const _ReportHeader({required this.engine, required this.companyId, required this.arabic});
  final CustomerAdminEngine engine;
  final String companyId;
  final bool arabic;

  @override
  Widget build(BuildContext context) {
    final r = engine.report(companyId);
    return Card(
      margin: const EdgeInsets.all(8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Wrap(
          spacing: 18,
          runSpacing: 6,
          children: [
            Text('${arabic ? 'الإجمالي' : 'Total'}: ${r['total']}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            Text('${arabic ? 'قيد الموافقة' : 'Pending'}: ${r['by_state']['pending'] ?? 0}'),
            Text('${arabic ? 'النشطون' : 'Active'}: ${r['by_state']['approved'] ?? 0}'),
            Text('${arabic ? 'المرفوضون' : 'Rejected'}: ${r['by_state']['rejected'] ?? 0}'),
            Text('${arabic ? 'إجمالي السقف الائتماني المعتمد' : 'Approved credit total'}: ${r['approved_credit_total']}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}

class _CustomerList extends StatelessWidget {
  const _CustomerList({
    required this.engine,
    required this.companyId,
    required this.state,
    required this.page,
    required this.pageSize,
    required this.arabic,
    required this.onChanged,
    required this.onPage,
  });

  final CustomerAdminEngine engine;
  final String companyId;
  final String? state;
  final int page;
  final int pageSize;
  final bool arabic;
  final VoidCallback onChanged;
  final void Function(int) onPage;

  @override
  Widget build(BuildContext context) {
    final p = engine.page(
        companyId: companyId, state: state, page: page, pageSize: pageSize);
    if (p.rows.isEmpty) {
      return Center(child: Text(arabic ? 'لا توجد طلبات في هذه الحالة' : 'No submissions in this state'));
    }
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            itemCount: p.rows.length,
            itemBuilder: (context, i) {
              final r = p.rows.elementAt(i);
              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: ListTile(
                  leading: Icon(switch (r['state']) {
                    'approved' => Icons.check_circle,
                    'rejected' => Icons.cancel,
                    _ => Icons.hourglass_top,
                  }, color: switch (r['state']) {
                    'approved' => Colors.green.shade700,
                    'rejected' => Colors.red.shade700,
                    _ => Colors.amber.shade800,
                  }),
                  title: Text('${r['name']}${r['kind'] == 'credit' ? ' — ${arabic ? 'ائتمان' : 'credit'}' : ''}'),
                  subtitle: Text(
                    '${r['phone'] ?? ''} • ${arabic ? 'المستوى' : 'Tier'}: ${r['tier']}'
                    '${(r['credit_limit'] as int? ?? 0) > 0 ? ' • ${arabic ? 'السقف' : 'Limit'}: ${r['credit_limit']}' : ''}'),
                  trailing: Wrap(
                    spacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      // نفس فلسفة شاشة الطلبات والموافقات: أخضر للموافقة وأحمر للرفض
                      if (r['state'] != 'approved')
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.green.shade700,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(44, 36),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          onPressed: () {
                            engine.approve(
                                submissionId: r['id'] as String,
                                companyId: companyId,
                                decidedBy: 'admin');
                            onChanged();
                          },
                          icon: const Icon(Icons.check, size: 18),
                          label: Text(arabic ? 'موافقة' : 'Approve',
                              style: const TextStyle(fontSize: 12)),
                        ),
                      if (r['state'] != 'rejected')
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.red.shade700,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(44, 36),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          onPressed: () {
                            engine.reject(
                                submissionId: r['id'] as String,
                                companyId: companyId,
                                reason: arabic ? 'قرار إداري' : 'Admin decision',
                                decidedBy: 'admin');
                            onChanged();
                          },
                          icon: const Icon(Icons.close, size: 18),
                          label: Text(arabic ? 'رفض' : 'Reject',
                              style: const TextStyle(fontSize: 12)),
                        ),
                      // رفع المستوى حسب درجات التصنيف
                      PopupMenuButton<String>(
                        tooltip: arabic ? 'رفع المستوى' : 'Upgrade tier',
                        icon: const Icon(Icons.upgrade),
                        onSelected: (tier) {
                          engine.upgradeTier(
                              submissionId: r['id'] as String,
                              companyId: companyId,
                              tier: tier,
                              creditLimit: switch (tier) {
                                'regular' => 5000,
                                'vip' => 20000,
                                _ => 0,
                              },
                              decidedBy: 'admin');
                          onChanged();
                        },
                        itemBuilder: (_) => [
                          for (final t in CustomerAdminEngine.tiers.skip(1))
                            PopupMenuItem(value: t, child: Text(t.toUpperCase())),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        // ترقيم الصفحات
        Padding(
          padding: const EdgeInsets.all(6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                onPressed: page > 0 ? () => onPage(page - 1) : null,
                icon: const Icon(Icons.chevron_right),
              ),
              Text('${page + 1} / ${(p.total / pageSize).ceil()}'),
              IconButton(
                onPressed: p.hasMore ? () => onPage(page + 1) : null,
                icon: const Icon(Icons.chevron_left),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

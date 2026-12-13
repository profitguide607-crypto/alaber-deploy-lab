import '../../core/widgets/header_tools.dart';
import 'company_first_picker.dart';
import '../../core/widgets/status_snack.dart';
import '../search/search_field.dart';

import 'package:flutter/material.dart';

import '../../core/authorization/permission_policy.dart';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/formatting/financial_numbers.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../../core/theme/brand_components.dart';
import '../../core/widgets/currency_selector.dart';
import 'collection_agents.dart';
import 'receipt_voucher.dart';
import 'default_chart_of_accounts.dart';
import 'document_inline_revision.dart';
import '../../core/printing/snapshot_document_action.dart';
import '../../core/printing/record_print_projection.dart';

part 'receipt_voucher_dialog.dart';

/// سند قبض متقدم: تحصيل مستقل إلى صندوق أو بنك أو محفظة أو عهدة محصل،
/// بالعملة والتاريخ، مع قيد مزدوج متوازن ومعاينة القيد قبل الحفظ.
/// لا يحوّل عملة أي فاتورة، ولا يغيّر مبالغها.
class ReceiptVoucherScreen extends ConsumerStatefulWidget {
  const ReceiptVoucherScreen({super.key});
  @override
  ConsumerState<ReceiptVoucherScreen> createState() =>
      _ReceiptVoucherScreenState();
}

class _ReceiptVoucherScreenState extends ConsumerState<ReceiptVoucherScreen> {
  String? _roleFilter;
  int? _editingIndex;

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(localDatabaseProvider);
    final company = ref.watch(selectedCompanyProvider);
    final session = ref.watch(sessionProvider).asData?.value;
    final allowed = PermissionPolicy.route(
      session,
      '/admin/receipt-vouchers',
      companyId: company,
    );
    return Scaffold(
      appBar: AppBar(
        actions: const [HeaderTools()],
        title: const Text('سندات القبض'),
      ),
      floatingActionButton: allowed && company != null
          ? FloatingActionButton.extended(
              onPressed: () => _openDialog(company),
              icon: const Icon(Icons.add),
              label: const Text('سند قبض'),
            )
          : null,
      body: !allowed
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('ليس لديك صلاحية تسجيل التحصيل.'),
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
    final service = ReceiptVoucherService(store);
    final all = service.list(company);
    final rows = _roleFilter == null
        ? all
        : all.where((r) => r['destination_role'] == _roleFilter).toList();
    final roles = <String>{
      for (final row in all) '${row['destination_role'] ?? ''}',
    }..remove('');
    return Column(
      children: <Widget>[
        // R163: التعديل داخل الشاشة الأصلية — لا ورقة موازية.
        if (_editingIndex != null)
          InlineDocumentRevision(
            key: const Key('rv-inline-revision'),
            store: store,
            kind: 'receipt_voucher',
            company: company,
            rows: rows,
            initialIndex: _editingIndex!,
            onChanged: () => setState(() {}),
            onClose: () => setState(() => _editingIndex = null),
          ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: Row(
            children: <Widget>[
              ChoiceChip(
                label: const Text('الكل'),
                selected: _roleFilter == null,
                onSelected: (_) => setState(() => _roleFilter = null),
              ),
              for (final role in roles) ...<Widget>[
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(
                    ReceiptVoucherService.accountLabel(store, company, role),
                  ),
                  selected: _roleFilter == role,
                  onSelected: (_) => setState(() => _roleFilter = role),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: rows.isEmpty
              ? const Center(child: Text('لا توجد سندات قبض بعد.'))
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                  itemCount: rows.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final row = rows[index];
                    return Card(
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            // R165: التنقّل «السابق (رقم السند) التالي» وزر
                            // 📝 أيقونة فقط — تحت الاسم في كل بطاقة (مرحّل
                            // وغير مرحّل) بفلسفة شاشة الكتالوج. تحصيل
                            // الفواتير لا يُعدَّل (يُدار من الفاتورة).
                            Row(
                              children: <Widget>[
                                IconButton(
                                  tooltip: 'السابق',
                                  onPressed: index <= 0 ? null : () {},
                                  icon: const Icon(Icons.chevron_right),
                                ),
                                Expanded(
                                  child: Text(
                                    '${row['voucher_number'] ?? row['id']}',
                                    textAlign: TextAlign.center,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'التالي',
                                  onPressed: index >= rows.length - 1
                                      ? null
                                      : () {},
                                  icon: const Icon(Icons.chevron_left),
                                ),
                                if (row['source'] != 'invoice')
                                  IconButton(
                                    key: Key('rv-edit-$index'),
                                    tooltip: 'تعديل السند',
                                    onPressed: () =>
                                        setState(() => _editingIndex = index),
                                    icon: const Icon(Icons.edit_outlined,
                                        size: 18),
                                  ),
                              ],
                            ),
                            Text(
                              _money(
                                (row['amount_minor'] as num?)?.toInt() ?? 0,
                                '${row['currency']}',
                              ),
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            SnapshotDocumentAction(
                              companyId: company,
                              documentId: '${row['id']}',
                              label: 'معاينة السند',
                              canRead: (r) =>
                                  r.read(selectedCompanyProvider) == company &&
                                  PermissionPolicy.route(
                                    r.read(sessionProvider).asData?.value,
                                    '/admin/receipt-vouchers',
                                    companyId: company,
                                  ),
                              snapshot: (r) => RecordPrintProjection(
                                LocalEntityStore(
                                  r.read(localDatabaseProvider).requireValue,
                                ),
                                company,
                              ).voucher('${row['id']}'),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${row['destination_label'] ?? ReceiptVoucherService.accountLabel(store, company, '${row['destination_role']}')}',
                            ),
                            Text(
                              row['source'] == 'invoice'
                                  ? 'تحصيل فاتورة ${row['invoice_number'] ?? row['invoice_id']}'
                                  : 'سند قبض',
                            ),
                            Text('${row['memo'] ?? ''}'),
                            Text(
                              _stamp(row['at']),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Future<void> _openDialog(String company) async {
    final store = LocalEntityStore(
      ref.read(localDatabaseProvider).requireValue,
    );
    final accounts = store
        .list('ledger_account')
        .where(
          (r) =>
              (r['_company'] ?? r['company_id']) == company &&
              (r['is_posting'] == 1 || r['is_posting'] == true) &&
              r['account_type'] == 'asset' &&
              (ReceiptVoucherService.destinationRoles.contains(
                    '${r['role']}',
                  ) ||
                  AgentAccounts.collectorRoles.contains('${r['role']}')),
        )
        .toList();
    if (accounts.isEmpty) {
      _snack('دليل الحسابات لا يحتوي حساب صندوق أو بنك أو محفظة.');
      return;
    }
    final currencies = store.list('currency');
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _VoucherDialog(
        company: company,
        accounts: accounts,
        currencies: currencies,
        store: store,
        actor: ref.read(sessionProvider).asData?.value?.id ?? '',
      ),
    );
    if (result == true && mounted) setState(() {});
  }

  void _snack(String text) {
    if (!mounted) return;
    // R166: شريط الإشعار الملون — النجاح أخضر والفشل أحمر.
    showStatusSnack(context, text, status: snackStatusOf(text));
  }

  static String _stamp(Object? iso) {
    final text = iso?.toString() ?? '';
    return text.length < 16
        ? text
        : '${text.substring(0, 10)} ${text.substring(11, 16)}';
  }

  String _money(int minor, String currency) {
    final store = LocalEntityStore(
      ref.read(localDatabaseProvider).requireValue,
    );
    final digits = (store.get('currency', currency)?['minor_unit'] as num?)
        ?.toInt();
    return digits == null
        ? 'عملة غير مهيأة'
        : '${FinancialNumbers.formatMinor(minor, digits)} $currency';
  }
}

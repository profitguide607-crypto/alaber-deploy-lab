import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../orders/customer_statement_repository.dart';
import 'manual_sales_repository.dart';
import '../orders/invoice_download_actions.dart';
import '../reports/report_csv_exporter.dart';

import '../../core/session/session_providers.dart';
import '../../core/routing/app_preferences.dart';

class ManualSalesInvoiceReportSection extends ConsumerStatefulWidget {
  const ManualSalesInvoiceReportSection({
    required this.companyId,
    required this.customers,
    this.variants = const [],
    super.key,
  });

  final String companyId;
  final List<StatementCustomer> customers;
  final List<Map<String, dynamic>> variants;

  @override
  ConsumerState<ManualSalesInvoiceReportSection> createState() =>
      _ManualSalesInvoiceReportSectionState();
}

/// بطاقة مؤشر علوي موحّدة لرأس التقرير.
class _KpiCard extends StatelessWidget {
  const _KpiCard(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(10),
      child: Column(
        children: [
          Text(
            value,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    ),
  );
}

class _ManualSalesInvoiceReportSectionState
    extends ConsumerState<ManualSalesInvoiceReportSection> {
  final _search = TextEditingController();
  String _query = '';
  String _customerId = '';
  String _paymentMethod = 'all';
  String _variantId = '';
  String _currency = '';
  DateTime? _from;
  DateTime? _to;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant ManualSalesInvoiceReportSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.companyId != widget.companyId) {
      _search.clear();
      _query = '';
      _customerId = '';
      _paymentMethod = 'all';
      _variantId = '';
      _currency = '';
      _from = null;
      _to = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final reportAsync = ref.watch(
      manualSalesReportProvider((
        companyId: widget.companyId,
        query: _query,
        customerId: _customerId,
        paymentMethod: _paymentMethod,
        variantId: _variantId,
        from: _from == null ? '' : _from!.toIso8601String().substring(0, 10),
        to: _to == null ? '' : _to!.toIso8601String().substring(0, 10),
      )),
    );
    final report = reportAsync.asData?.value ?? const <Map<String, dynamic>>[];
    // فلتر العملة يُطبَّق محلياً على الصفوف المطابقة بعد الجلب.
    final visible = _currency.isEmpty
        ? report
        : report
              .where((row) => '${row['currency']}' == _currency)
              .toList(growable: false);
    // R173: ملخص الإجماليات للفواتير المطابقة — نفس أعمدة تقارير السندات
    // (الإجمالي قبل الضريبة/الضريبة/الإجمالي) مباشرة من صفوف التقرير.
    final totals = <String, (int, int, int)>{};
    for (final row in visible) {
      final currency = row["currency"]?.toString().trim() ?? "";
      if (currency.isEmpty) continue;
      final previous = totals[currency] ?? (0, 0, 0);
      totals[currency] = (
        previous.$1 + ((row["subtotal_minor"] as num?)?.toInt() ?? 0),
        previous.$2 + ((row["tax_minor"] as num?)?.toInt() ?? 0),
        previous.$3 + ((row["total_minor"] as num?)?.toInt() ?? 0),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _search,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            labelText: 'بحث برقم الفاتورة أو الطلب أو اسم العميل',
            suffixIcon: IconButton(
              tooltip: 'تطبيق البحث',
              onPressed: () => setState(() => _query = _search.text.trim()),
              icon: const Icon(Icons.search),
            ),
          ),
          onSubmitted: (value) => setState(() => _query = value.trim()),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _customerId,
                decoration: const InputDecoration(labelText: 'العميل'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('كل العملاء')),
                  ...widget.customers.map(
                    (customer) => DropdownMenuItem(
                      value: customer.id,
                      child: Text(customer.name),
                    ),
                  ),
                ],
                onChanged: (value) => setState(() => _customerId = value ?? ''),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _paymentMethod,
                decoration: const InputDecoration(labelText: 'التسوية'),
                items: const [
                  DropdownMenuItem(value: 'all', child: Text('نقدي وآجل')),
                  DropdownMenuItem(value: 'cash', child: Text('نقدي')),
                  DropdownMenuItem(value: 'credit', child: Text('آجل')),
                ],
                onChanged: (value) =>
                    setState(() => _paymentMethod = value ?? 'all'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _variantId,
                decoration: const InputDecoration(labelText: 'الصنف'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('كل الأصناف')),
                  ...widget.variants.map(
                    (row) => DropdownMenuItem(
                      value: '${row['variant_id']}',
                      child: Text(
                        '${row['name_ar'] ?? row['name'] ?? row['variant_id']}',
                      ),
                    ),
                  ),
                ],
                onChanged: (value) => setState(() => _variantId = value ?? ''),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _currency,
                decoration: const InputDecoration(labelText: 'العملة'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('كل العملات')),
                  for (final code
                      in report
                          .map((row) => '${row['currency']}')
                          .toSet()
                          .toList()
                        ..sort())
                    DropdownMenuItem(value: code, child: Text(code)),
                ],
                onChanged: (value) => setState(() => _currency = value ?? ''),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _from ?? DateTime.now(),
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null) setState(() => _from = picked);
                },
                icon: const Icon(Icons.date_range, size: 18),
                label: Text(
                  _from == null
                      ? 'من تاريخ'
                      : _from!.toIso8601String().substring(0, 10),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _to ?? DateTime.now(),
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null) setState(() => _to = picked);
                },
                icon: const Icon(Icons.date_range, size: 18),
                label: Text(
                  _to == null
                      ? 'إلى تاريخ'
                      : _to!.toIso8601String().substring(0, 10),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        // مؤشرات أعلى التقرير: عدد الفواتير، العملاء الفريدون، أحدث فاتورة.
        Row(
          children: [
            Expanded(child: _KpiCard('عدد الفواتير', '${visible.length}')),
            const SizedBox(width: 8),
            Expanded(
              child: _KpiCard(
                'عملاء فريدون',
                '${visible.map((r) => '${r['customer_name']}'.trim()).toSet().length}',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _KpiCard(
                'أحدث فاتورة',
                visible.isEmpty
                    ? '—'
                    : visible
                          .map((r) => '${r['issued_at']}'.split('T').first)
                          .reduce((a, b) => a.compareTo(b) >= 0 ? a : b),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            key: const Key('sales-report-csv'),
            onPressed: visible.isEmpty
                ? null
                : () async {
                    final buffer = StringBuffer(
                      'invoice_number,customer,status,issued_at,total,currency\n',
                    );
                    for (final row in visible) {
                      buffer.writeln(
                        "${row['invoice_number']},${row['customer_name']},${row['status']},${row['issued_at']},${row['total_minor']},${row['currency']}",
                      );
                    }
                    await saveCsvReport(
                      'manual-sales-invoice-report.csv',
                      buffer.toString(),
                    );
                  },
            icon: const Icon(Icons.download_outlined, size: 18),
            label: const Text('تصدير CSV'),
          ),
        ),
        const SizedBox(height: 12),
        if (reportAsync.isLoading) const LinearProgressIndicator(),
        if (reportAsync.hasError) const Text('تعذر تحميل التقرير.'),
        if (!reportAsync.isLoading && !reportAsync.hasError && visible.isEmpty)
          const Text('لا توجد فواتير إدارية مطابقة للفلاتر.'),
        if (report.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'الإجماليات (${visible.length} فاتورة)',
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  for (final entry in totals.entries) ...[
                    Text("قبل الضريبة: ${entry.value.$1} ${entry.key}"),
                    Text("الضريبة: ${entry.value.$2} ${entry.key}"),
                    Text(
                      "إجمالي الفواتير: ${entry.value.$3} ${entry.key}",
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ],
              ),
            ),
          ),
        for (final row in visible.take(20))
          Card(
            child: ListTile(
              leading: Icon(
                row['payment_method'] == 'cash'
                    ? Icons.payments_outlined
                    : Icons.schedule_outlined,
              ),
              title: Text('${row['invoice_number']} · ${row['customer_name']}'),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${row['status']} · ${row['issued_at']}'),
                  if (row['id'] is String &&
                      ref.watch(selectedCompanyProvider) == widget.companyId &&
                      row['local_pending'] != true &&
                      ref
                              .watch(sessionProvider)
                              .asData
                              ?.value
                              ?.hasPermissionFor(
                                widget.companyId,
                                'accounting:read',
                              ) ==
                          true)
                    InvoiceDownloadActions(
                      companyId: widget.companyId,
                      invoiceId: row['id'] as String,
                    ),
                ],
              ),
              trailing: Text('${row['total_minor']} ${row['currency']}'),
              onTap: row['status'] == 'posted' && row['local_pending'] != true
                  // R163: «عرض» ينقل إلى المستند الأصلي مباشرة — التعديل من
                  // داخل شاشة الفاتورة الأصلية، لا من التقرير.
                  ? () => context.push('/admin/manual-sales')
                  : null,
            ),
          ),
      ],
    );
  }
}

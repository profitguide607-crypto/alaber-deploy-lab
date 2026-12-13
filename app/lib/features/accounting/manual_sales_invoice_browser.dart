import 'package:flutter/material.dart';

import '../orders/customer_statement_repository.dart';
import 'manual_sales_invoice_report_section.dart';

/// الترقيم الآلي القصير: أرقام فقط (1، 2، 3…) — بلا حروف ولا حشو أصفار.
/// يُشتق من أعلى رقم مرحّل (max+1) فلا تتولد فجوات، وبيانات MS- القديمة
/// تبقى محفوظة كما هي دون إعادة ترقيم.
String newManualSalesNumber([List<Map<String, dynamic>> posted = const []]) {
  var last = 0;
  for (final row in posted) {
    final text = '${row['invoice_number'] ?? ''}';
    if (!RegExp(r'^\d+$').hasMatch(text)) continue;
    final n = int.tryParse(text);
    if (n != null && n > last) last = n;
  }
  return '${last + 1}';
}

class ManualSalesInvoiceBrowser extends StatefulWidget {
  const ManualSalesInvoiceBrowser({
    super.key,
    required this.draftNumber,
    required this.posted,
    required this.companyId,
    required this.customers,
  });
  final String draftNumber;
  final List<Map<String, dynamic>> posted;
  final String companyId;
  final List<StatementCustomer> customers;

  @override
  State<ManualSalesInvoiceBrowser> createState() =>
      _ManualSalesInvoiceBrowserState();
}

class _ManualSalesInvoiceBrowserState extends State<ManualSalesInvoiceBrowser> {
  String? _number;
  @override
  Widget build(BuildContext context) {
    final rows =
        widget.posted.where((r) => r['invoice_number'] is String).toList()
          ..sort((a, b) {
            final date = '${b['booked_at']}'.compareTo('${a['booked_at']}');
            return date == 0
                ? '${b['invoice_number']}'.compareTo('${a['invoice_number']}')
                : date;
          });
    final index = rows.indexWhere((r) => r['invoice_number'] == _number);
    final row = index < 0 ? null : rows[index];
    void select(int i) => setState(
      () => _number = i < 0 ? null : rows[i]['invoice_number'] as String,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          textDirection: TextDirection.rtl,
          children: [
            Expanded(
              child: TextFormField(
                key: ValueKey(row?['invoice_number'] ?? widget.draftNumber),
                initialValue: '${row?['invoice_number'] ?? widget.draftNumber}',
                readOnly: true,
                decoration: InputDecoration(
                  labelText: row == null
                      ? 'رقم الفاتورة'
                      : 'رقم الفاتورة المرحّلة',
                ),
              ),
            ),
            IconButton(
              tooltip: 'الفاتورة السابقة',
              icon: const Icon(Icons.chevron_right),
              onPressed: index + 1 < rows.length
                  ? () => select(index + 1)
                  : null,
            ),
            IconButton(
              tooltip: 'الفاتورة التالية',
              icon: const Icon(Icons.chevron_left),
              onPressed: index >= 0 ? () => select(index - 1) : null,
            ),
            IconButton(
              tooltip: 'بحث في الفواتير المحلية',
              icon: const Icon(Icons.search),
              onPressed: rows.isEmpty
                  ? null
                  : () async {
                      final number = await showSearch<String?>(
                        context: context,
                        delegate: _InvoiceSearch(rows),
                      );
                      if (mounted && number != null) {
                        setState(() => _number = number);
                      }
                    },
            ),
          ],
        ),
        if (row != null)
          Card(
            child: ListTile(
              title: Text(
                '${row['customer_name'] ?? row['customer_id'] ?? ''}',
              ),
              subtitle: Text(
                'عرض فقط · ${row['total_minor']} ${row['currency']}',
              ),
              trailing: TextButton(
                onPressed: () => select(-1),
                child: const Text('العودة إلى المسودة'),
              ),
            ),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (context) => Dialog.fullscreen(
                child: Scaffold(
                  appBar: AppBar(title: const Text('تقارير فواتير المبيعات')),
                  body: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (rows.isNotEmpty) ...[
                        const Text('الفواتير المرحّلة محلياً'),
                        for (final item in rows)
                          ListTile(
                            title: Text('${item['invoice_number']}'),
                            trailing: Text(
                              '${item['total_minor']} ${item['currency']}',
                            ),
                          ),
                        const Divider(),
                      ],
                      const Text('الفواتير الصادرة من السيرفر'),
                      ManualSalesInvoiceReportSection(
                        companyId: widget.companyId,
                        customers: widget.customers,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            icon: const Icon(Icons.summarize_outlined),
            label: const Text('تقارير فواتير المبيعات'),
          ),
        ),
      ],
    );
  }
}

class _InvoiceSearch extends SearchDelegate<String?> {
  _InvoiceSearch(this.rows);
  final List<Map<String, dynamic>> rows;
  @override
  List<Widget> buildActions(BuildContext context) => [
    IconButton(onPressed: () => query = '', icon: const Icon(Icons.clear)),
  ];
  @override
  Widget buildLeading(BuildContext context) =>
      BackButton(onPressed: () => close(context, null));
  @override
  Widget buildResults(BuildContext context) => buildSuggestions(context);
  @override
  Widget buildSuggestions(BuildContext context) => ListView(
    children: [
      for (final row in rows)
        if ('${row['invoice_number']} ${row['customer_name'] ?? ''}'
            .toLowerCase()
            .contains(query.trim().toLowerCase()))
          ListTile(
            title: Text(row['invoice_number'] as String),
            subtitle: Text('${row['customer_name'] ?? ''}'),
            onTap: () => close(context, row['invoice_number'] as String),
          ),
    ],
  );
}

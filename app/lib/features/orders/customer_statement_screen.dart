import '../../core/widgets/header_tools.dart';
import '../customers/customer_directory_panel.dart';
import '../../core/routing/app_preferences.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/session/session_providers.dart';
import '../catalog/catalog_repository.dart';
import 'customer_statement_repository.dart';
import 'customer_statement_strings.dart';
import '../../core/printing/snapshot_document_action.dart';
import '../../core/formatting/financial_numbers.dart';

class CustomerStatementScreen extends ConsumerStatefulWidget {
  const CustomerStatementScreen({super.key});
  @override
  ConsumerState<CustomerStatementScreen> createState() =>
      _CustomerStatementScreenState();
}

class _CustomerStatementScreenState
    extends ConsumerState<CustomerStatementScreen> {
  final _search = TextEditingController();
  String? _companyId;
  String? _customerId;
  String _query = '';
  late DateTime _from = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _to = DateTime.now();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = CustomerStatementStrings(context);
    final session = ref.watch(sessionProvider).asData?.value;
    if (session == null ||
        !session.hasPermissionInAnyCompany('accounting:read')) {
      return Scaffold(
        appBar: AppBar(actions: const [HeaderTools()], title: Text(s.title)),
        body: Center(child: Text(s.permission)),
      );
    }
    final companies = ref.watch(statementCompaniesProvider);
    final available = (companies.asData?.value ?? const <StatementCompany>[])
        .where((item) => session.hasPermissionFor(item.id, 'accounting:read'))
        .toList();
    final selectedCompanyId = available.any((item) => item.id == _companyId)
        ? _companyId
        : available.firstOrNull?.id;
    final selectedCompany = available
        .where((item) => item.id == selectedCompanyId)
        .firstOrNull;
    final currencies =
        ref.watch(currenciesProvider).asData?.value ?? const <CurrencyUnit>[];
    final unit = currencies
        .where((item) => item.code == selectedCompany?.currency)
        .firstOrNull;

    return Scaffold(
      appBar: AppBar(actions: const [HeaderTools()], title: Text(s.title)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (selectedCompanyId == ref.watch(selectedCompanyProvider))
            const CustomerDirectoryPanel(),
          companies.when(
            loading: () => const LinearProgressIndicator(),
            error: (_, _) => _retry(s),
            data: (_) => available.isEmpty
                ? Text(s.selectCompany)
                : DropdownButtonFormField<String>(
                    initialValue: selectedCompanyId,
                    decoration: InputDecoration(labelText: s.company),
                    items: [
                      for (final item in available)
                        DropdownMenuItem(
                          value: item.id,
                          child: Text(
                            '${item.label(s.isArabic)} · ${item.currency}',
                          ),
                        ),
                    ],
                    onChanged: (value) => setState(() {
                      _companyId = value;
                      _customerId = null;
                    }),
                  ),
          ),
          const SizedBox(height: 12),
          if (selectedCompanyId != null) ...[
            TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                labelText: s.findCustomer,
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  tooltip: s.search,
                  onPressed: () => setState(() => _query = _search.text.trim()),
                  icon: const Icon(Icons.search),
                ),
              ),
              onSubmitted: (value) => setState(() => _query = value.trim()),
            ),
            const SizedBox(height: 8),
            _customerPicker(selectedCompanyId, s),
          ],
          const SizedBox(height: 12),
          if (selectedCompanyId != null && _customerId != null)
            _statement(
              selectedCompanyId,
              _customerId!,
              selectedCompany?.currency ?? '',
              unit,
              s,
            ),
          if (_customerId == null && selectedCompanyId != null)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text(s.chooseCustomer),
            ),
        ],
      ),
    );
  }

  Widget _customerPicker(String companyId, CustomerStatementStrings s) {
    final customers = ref.watch(
      statementCustomersProvider((companyId: companyId, query: _query)),
    );
    return customers.when(
      loading: () => const LinearProgressIndicator(),
      error: (_, _) => _retry(
        s,
        onRetry: () => ref.invalidate(
          statementCustomersProvider((companyId: companyId, query: _query)),
        ),
      ),
      data: (items) => items.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(12),
              child: Text(s.noCustomers),
            )
          : SizedBox(
              height: items.length > 3 ? 220 : items.length * 76.0,
              child: ListView.builder(
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final customer = items[index];
                  return Card(
                    child: ListTile(
                      selected: customer.id == _customerId,
                      leading: const Icon(Icons.person_outline),
                      title: Text(customer.name),
                      subtitle: Text(
                        [customer.email, customer.phone]
                            .whereType<String>()
                            .where((v) => v.isNotEmpty)
                            .join(' · '),
                      ),
                      trailing: Text(s.customerType(customer.type)),
                      onTap: () => setState(() => _customerId = customer.id),
                    ),
                  );
                },
              ),
            ),
    );
  }

  Widget _statement(
    String companyId,
    String customerId,
    String currency,
    CurrencyUnit? unit,
    CustomerStatementStrings s,
  ) {
    final from = _iso(_from);
    final to = _iso(_to);
    final query = (
      companyId: companyId,
      customerId: customerId,
      from: from,
      to: to,
    );
    final statement = ref.watch(customerStatementProvider(query));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OutlinedButton.icon(
          onPressed: () => _chooseDates(),
          icon: const Icon(Icons.date_range),
          label: Text('${s.dateRange}: $from — $to'),
        ),
        const SizedBox(height: 8),
        statement.when(
          loading: () => const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            ),
          ),
          error: (_, _) => _retry(
            s,
            onRetry: () => ref.invalidate(customerStatementProvider(query)),
          ),
          data: (value) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _metric(s.opening, value.openingMinor, currency, unit),
                  _metric(s.debit, value.debitMinor, currency, unit),
                  _metric(s.credit, value.creditMinor, currency, unit),
                  _metric(s.closing, value.closingMinor, currency, unit),
                ],
              ),
              SnapshotDocumentAction(
                companyId: companyId,
                documentId: 'statement-$customerId',
                scopeKey: '$companyId:$customerId:$from:$to',
                label: 'معاينة كشف الحساب',
                canRead: (r) =>
                    _customerId == customerId &&
                    _iso(_from) == from &&
                    _iso(_to) == to &&
                    r
                            .read(sessionProvider)
                            .asData
                            ?.value
                            ?.hasPermissionFor(companyId, 'accounting:read') ==
                        true,
                snapshot: (r) {
                  if (unit == null) {
                    throw StateError('statement_currency_unit_required');
                  }
                  final company = r
                      .read(statementCompaniesProvider)
                      .asData
                      ?.value
                      .where((c) => c.id == companyId)
                      .firstOrNull;
                  if (company == null || company.currency != currency) {
                    throw StateError('statement_scope_changed');
                  }
                  String amount(int n) =>
                      '${FinancialNumbers.formatMinor(n, unit.minorUnit)} $currency';
                  return DocumentSnapshot(
                    title: 'كشف حساب عميل',
                    report: true,
                    companyName: company.label(true),
                    identity: '$customerId — $from / $to',
                    fields: [
                      ('العميل', value.customer.name),
                      ('من تاريخ', from),
                      ('إلى تاريخ', to),
                      ('العملة', currency),
                    ],
                    sections: [
                      (
                        'الأرصدة والإجماليات',
                        [
                          ('الرصيد الافتتاحي', amount(value.openingMinor)),
                          ('إجمالي المدين', amount(value.debitMinor)),
                          ('إجمالي الدائن', amount(value.creditMinor)),
                          ('الرصيد الختامي', amount(value.closingMinor)),
                        ],
                      ),
                      for (final line in value.rows)
                        (
                          line.number,
                          [
                            ('التاريخ', line.date),
                            ('البيان', line.description),
                            ('مدين', amount(line.debitMinor)),
                            ('دائن', amount(line.creditMinor)),
                          ],
                        ),
                    ],
                    notice: 'نسخة من كشف الحساب المعروض في الفترة والعملة المحددتين؛ لا تحويل للعملات أو مصادقة خارجية.',
                  );
                },
              ),
              const SizedBox(height: 12),
              if (value.rows.isEmpty)
                Text(s.noMovements)
              else
                for (final row in value.rows)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.receipt_long_outlined),
                      title: Text(row.description),
                      subtitle: Text(
                        '${row.number} · ${row.date.length >= 10 ? row.date.substring(0, 10) : row.date}',
                      ),
                      isThreeLine: true,
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (row.debitMinor > 0)
                            Text(
                              '${s.debit}: ${_money(row.debitMinor, currency, unit)}',
                            ),
                          if (row.creditMinor > 0)
                            Text(
                              '${s.credit}: ${_money(row.creditMinor, currency, unit)}',
                            ),
                        ],
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _metric(
    String label,
    int amount,
    String currency,
    CurrencyUnit? unit,
  ) => SizedBox(
    width: 230,
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 4),
            Text(
              _money(amount, currency, unit),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
        ),
      ),
    ),
  );

  String _money(int value, String currency, CurrencyUnit? unit) =>
      unit?.format(value) ??
      CustomerStatementStrings(context).minorAmount(value, currency);
  String _iso(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  Future<void> _chooseDates() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      initialDateRange: DateTimeRange(start: _from, end: _to),
    );
    if (range != null && mounted) {
      setState(() {
        _from = range.start;
        _to = range.end;
      });
    }
  }

  Widget _retry(CustomerStatementStrings s, {VoidCallback? onRetry}) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(s.loadError),
        TextButton.icon(
          onPressed:
              onRetry ?? () => ref.invalidate(statementCompaniesProvider),
          icon: const Icon(Icons.refresh),
          label: Text(s.retry),
        ),
      ],
    ),
  );
}

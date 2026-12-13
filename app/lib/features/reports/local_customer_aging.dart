import '../../core/database/local_entity_store.dart';
import '../accounting/default_chart_of_accounts.dart';
import '../catalog/engine/catalog_stock.dart';
import 'customer_aging_evidence.dart';
import 'customer_statement_evidence.dart';

/// Local-only, functional-currency aging at posting date. No rates or due dates
/// are inferred, and no changes are made to invoices, receipts or allocations.
class LocalCustomerAging {
  LocalCustomerAging(this.store);
  final LocalEntityStore store;

  Map<String, dynamic> report(
    String company,
    String currency,
    DateTime asOf, {
    String? customerId,
  }) {
    final entity = store.get('company', company);
    if (entity == null ||
        !(entity['local_only'] == true || entity['local_only'] == 1) ||
        (entity['functional_currency'] ?? entity['currency']) != currency) {
      throw StateError('aging_functional_currency_required');
    }
    final accounts = store
        .list('ledger_account')
        .where((r) => (r['_company'] ?? r['company_id']) == company)
        .toList();
    final receivables = accounts
        .where((r) => r['role'] == ChartRole.receivableGeneral)
        .toList();
    if (receivables.length != 1 ||
        '${receivables.single['code'] ?? ''}'.isEmpty) {
      throw StateError('ledger_role_requires_configuration');
    }
    final people = store
        .list('customer')
        .where((r) => r['company_id'] == company)
        .toList();
    final known = <String>{};
    for (final person in people) {
      final id = person['id'];
      if (id is! String || id.isEmpty || !known.add(id)) {
        throw StateError('aging_customer_identity_invalid');
      }
    }
    if (customerId != null && !known.contains(customerId)) {
      throw StateError('customer_not_found');
    }
    final invoices = store
        .list('local_sales_invoice')
        .where((r) => r['company_id'] == company)
        .toList();
    final custody =
        invoices.map((r) => '${r['custody_account_code'] ?? ''}').toSet()
          ..remove('');
    final additional = accounts
        .where(
          (r) =>
              r['role'] == ChartRole.customerCredits ||
              r['role'] == 'customer_advances' ||
              custody.contains(r['code']),
        )
        .map((r) => '${r['code']}')
        .toSet();
    final code = '${receivables.single['code']}';
    final controls = {code, ...additional};
    final until = DateTime.utc(asOf.year, asOf.month, asOf.day + 1);
    final entries = store.list(StockBook.journalType);
    for (final entry in entries.where((r) => r['company_id'] == company)) {
      final at = DateTime.tryParse('${entry['booked_at']}');
      if (at == null) throw StateError('aging_journal_date_invalid');
      if (!at.toUtc().isBefore(until)) continue;
      final lines = entry['lines'];
      if (lines is! List) throw StateError('aging_journal_lines_invalid');
      if (lines.whereType<Map>().any((l) => controls.contains(l['account'])) &&
          !known.contains(entry['customer_id'])) {
        throw StateError('aging_customer_link_missing');
      }
    }
    final rows = <Map<String, dynamic>>[];
    for (final person in people) {
      if (customerId != null && person['id'] != customerId) continue;
      final history = CustomerStatementEvidence.read(
        entries: entries,
        company: company,
        customer: '${person['id']}',
        account: code,
        additionalAccounts: additional,
        from: DateTime.utc(1),
        until: until,
      );
      final row = CustomerAgingEvidence.read(
        history: {
          ...history,
          'customer': {'id': person['id']},
        },
        currency: currency,
        asOf: asOf,
      );
      rows.add({
        ...row,
        'nameAr': person['name'] ?? person['display_name'] ?? person['id'],
        'nameEn': person['name_en'] ?? person['name'] ?? person['id'],
      });
    }
    rows.sort((a, b) => '${a['customerId']}'.compareTo('${b['customerId']}'));
    const money = [
      ...CustomerAgingEvidence.bucketKeys,
      'receivableMinor',
      'customerCreditMinor',
      'ledgerClosingMinor',
    ];
    final totals = <String, dynamic>{};
    for (final key in money) {
      final total = rows.fold(
        BigInt.zero,
        (v, row) => v + BigInt.from(row[key] as int),
      );
      if (total.abs() > BigInt.from(9007199254740991)) {
        throw StateError('aging_amount_overflow');
      }
      totals[key] = total.toInt();
    }
    return {
      'kind': 'customer-aging',
      'currency': currency,
      'asOf': asOf.toIso8601String().substring(0, 10),
      'basis': 'journal_posting_date',
      'allocationPolicy': 'reporting_fifo_not_actual_settlement',
      'contractualOverdueCalculated': false,
      'dataFreshness': 'local_current_snapshot',
      'rows': rows,
      'totals': totals,
      'businessAcceptance': false,
    };
  }
}

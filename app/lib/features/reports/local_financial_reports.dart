import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/session/session_providers.dart';
import '../auth/auth_repository.dart';
import '../accounting/default_chart_of_accounts.dart';
import '../catalog/engine/catalog_stock.dart';
import 'local_sales_tax_report.dart';
import 'customer_statement_evidence.dart';
import 'local_customer_aging.dart';

class LocalFinancialReports {
  LocalFinancialReports(this.ref);
  final Ref ref;
  Future<LocalEntityStore> get store async =>
      LocalEntityStore(await ref.read(localDatabaseProvider.future));
  Future<bool> isLocal(String company) async {
    final row = (await store).get('company', company);
    return row?['local_only'] == true || row?['local_only'] == 1;
  }

  Future<void> authorize(
    String company, {
    String permission = 'reports:read',
  }) async {
    var user = ref.read(sessionProvider).asData?.value;
    if (user != null && user.isLocalOnly && !user.isGuest) {
      final row = (await store).get('session_user', user.id);
      user = row == null ? null : SessionUser.fromJson(row);
    }
    if (user == null ||
        !user.isActive ||
        user.mustChangePassword ||
        user.isGuest ||
        !user.hasPermissionFor(company, permission)) {
      throw StateError('permission_denied');
    }
  }

  DateTime date(String value) {
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
      throw StateError('date_range_invalid');
    }
    final parsed = DateTime.tryParse('${value}T00:00:00Z');
    if (parsed == null || parsed.toIso8601String().substring(0, 10) != value) {
      throw StateError('date_range_invalid');
    }
    return parsed;
  }

  Future<Map<String, dynamic>> report({
    required String kind,
    required List<String> companies,
    required String currency,
    required String from,
    required String to,
    required String asOf,
    String? customerId,
    String? costCenterId,
  }) async {
    if (companies.isEmpty) throw StateError('company_required');
    if (costCenterId != null) {
      throw StateError('local_cost_center_report_not_supported');
    }
    final local = await store;
    for (final company in companies) {
      await authorize(company);
    }
    if (kind == 'customer-aging') {
      if (companies.length != 1) {
        throw StateError('aging_single_company_required');
      }
      return LocalCustomerAging(
        local,
      ).report(companies.single, currency, date(asOf), customerId: customerId);
    }
    final start = kind == 'balance-sheet' ? DateTime.utc(1970) : date(from);
    final end = date(kind == 'balance-sheet' ? asOf : to)
        .add(const Duration(days: 1));
    if (!start.isBefore(end)) throw StateError('date_range_invalid');
    if (kind == 'sales-tax') {
      if (customerId != null) {
        throw StateError('tax_report_company_scope_required');
      }
      return LocalSalesTaxReport(local).report(companies, currency, start, end);
    }
    final debit = <String, int>{}, credit = <String, int>{};
    final accounts = <String, Map<String, dynamic>>{};
    for (final row
        in local
            .list('ledger_account')
            .where((r) => companies.contains(r['_company']))) {
      accounts['${row['_company']}:${row['code']}'] = row;
    }
    for (final entry in local.list(StockBook.journalType)) {
      if (kind == 'profit-and-loss' &&
          entry['source'] == 'annual_close' &&
          local.get(
                'local_fiscal_close',
                '${entry['company_id']}:${entry['fiscal_year']}',
              )?['journal_id'] ==
              entry['id']) {
        continue; // Report the year's activity, not its closing reversal.
      }
      if (!companies.contains(entry['company_id']) ||
          (customerId != null && entry['customer_id'] != customerId)) {
        continue;
      }
      final at = DateTime.tryParse('${entry['booked_at']}');
      if (at == null || at.isBefore(start) || !at.isBefore(end)) continue;
      if (entry['currency'] != currency) {
        throw StateError('local_fx_rates_required');
      }
      for (final line in (entry['lines'] as List).whereType<Map>()) {
        final key = '${entry['company_id']}:${line['account']}';
        debit[key] = (debit[key] ?? 0) + (line['debit'] as num).toInt();
        credit[key] = (credit[key] ?? 0) + (line['credit'] as num).toInt();
      }
    }
    final rows = <Map<String, dynamic>>[];
    int assets = 0,
        liabilities = 0,
        equity = 0,
        revenue = 0,
        expense = 0,
        totalDebit = 0,
        totalCredit = 0;
    for (final key in {...debit.keys, ...credit.keys}) {
      final account = accounts[key];
      if (account == null) throw StateError('posting_account_invalid');
      final dr = debit[key] ?? 0, cr = credit[key] ?? 0;
      final balance = dr - cr;
      final type = account['account_type'];
      totalDebit += dr;
      totalCredit += cr;
      if (type == 'asset') assets += balance;
      if (type == 'liability') liabilities -= balance;
      if (type == 'equity') equity -= balance;
      if (type == 'revenue') revenue -= balance;
      if (type == 'expense') expense += balance;
      if (kind == 'profit-and-loss' && !{'revenue', 'expense'}.contains(type)) {
        continue;
      }
      if (kind == 'balance-sheet' &&
          !{'asset', 'liability', 'equity'}.contains(type)) {
        continue;
      }
      rows.add({
        'code': account['code'],
        'nameAr': account['name_ar'],
        'nameEn': account['name_en'],
        'companyId': account['_company'],
        'debitMinor': dr,
        'creditMinor': cr,
        'amountMinor': type == 'revenue' ? -balance : balance,
        'balanceMinor': {'asset', 'expense'}.contains(type)
            ? balance
            : -balance,
      });
    }
    if (kind == 'balance-sheet' && revenue - expense != 0) {
      rows.add({
        'code': '',
        'nameAr': 'نتيجة الفترة',
        'nameEn': 'Current earnings',
        'balanceMinor': revenue - expense,
      });
    }
    return {
      'rows': rows,
      'currency': currency,
      'source': 'local_journal',
      'dataFreshness': 'local_current_snapshot',
      'companies': [
        for (final company in companies)
          {
            'companyCode': local.get('company', company)?['code'] ?? company,
            'functionalCurrency': currency,
          },
      ],
      'totals': switch (kind) {
        'trial-balance' => {
          'debitMinor': totalDebit,
          'creditMinor': totalCredit,
          'balanced': totalDebit == totalCredit,
        },
        'profit-and-loss' => {
          'revenueMinor': revenue,
          'expenseMinor': expense,
          'netIncomeMinor': revenue - expense,
        },
        'balance-sheet' => {
          'assetsMinor': assets,
          'liabilitiesMinor': liabilities,
          'equityMinor': equity + revenue - expense,
          'liabilitiesAndEquityMinor': liabilities + equity + revenue - expense,
          'balanced': assets == liabilities + equity + revenue - expense,
        },
        _ => throw StateError('unsupported_report'),
      },
    };
  }

  Future<Map<String, dynamic>> statement(
    String company,
    String customer,
    String from,
    String to,
  ) async {
    await authorize(company, permission: 'accounting:read');
    final local = await store;
    final person = local
        .list('customer')
        .where((r) => r['id'] == customer && r['company_id'] == company)
        .firstOrNull;
    if (person == null) throw StateError('customer_not_found');
    final start = date(from), end = date(to).add(const Duration(days: 1));
    if (!start.isBefore(end)) throw StateError('date_range_invalid');
    final accounts = local
        .list('ledger_account')
        .where(
          (r) =>
              r['_company'] == company &&
              r['role'] == ChartRole.receivableGeneral,
        )
        .toList();
    if (accounts.length != 1) {
      throw StateError('ledger_role_requires_configuration');
    }
    final code = '${accounts.single['code']}';
    // Customer liability balances must not disappear from a paid invoice's
    // statement. Internal transfers (advance -> receivable) cancel within this
    // account set; the cash/bank debit is deliberately NOT counted twice.
    final custodyCodes =
        local
            .list('local_sales_invoice')
            .where(
              (r) => r['company_id'] == company && r['customer_id'] == customer,
            )
            .map((r) => '${r['custody_account_code'] ?? ''}')
            .toSet()
          ..remove('');
    final related = local
        .list('ledger_account')
        .where(
          (r) =>
              r['_company'] == company &&
              (r['role'] == ChartRole.customerCredits ||
                  r['role'] == 'customer_advances' ||
                  custodyCodes.contains(r['code'])),
        );
    final additional = related.map((r) => '${r['code']}').toSet();
    final evidence = CustomerStatementEvidence.read(
      entries: local.list(StockBook.journalType),
      company: company,
      customer: customer,
      account: code,
      additionalAccounts: additional,
      from: start,
      until: end,
    );
    return {
      ...evidence,
      'customer': {
        ...person,
        'display_name': person['name'] ?? person['display_name'],
        'customer_type': person['kind'],
      },
    };
  }
}

final localFinancialReportsProvider = Provider(LocalFinancialReports.new);

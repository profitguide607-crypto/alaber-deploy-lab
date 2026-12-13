import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../core/database/local_entity_store.dart';
import '../catalog/engine/catalog_stock.dart';
import '../purchasing/purchase_posting.dart';
import 'fiscal_balance_evidence.dart';
import 'fiscal_stock_evidence.dart';
import 'default_chart_of_accounts.dart';

/// Read-only evidence, NOT a year-close or opening-balance posting contract.
/// A period lock alone cannot prove P&L closure or FX rollforward acceptance.
class LocalFiscalReview {
  LocalFiscalReview(this.store);
  final LocalEntityStore store;

  static DateTime date(String value) {
    final parsed = DateTime.tryParse('${value}T00:00:00Z');
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value) ||
        parsed == null ||
        parsed.toIso8601String().substring(0, 10) != value) {
      throw StateError('fiscal_review_date_invalid');
    }
    return parsed;
  }

  static String day(DateTime value) => value.toIso8601String().substring(0, 10);

  static List<String> range(String anchor, int year) {
    final configured = date(anchor);
    if (year < 1900 || year > 2198) {
      throw StateError('fiscal_review_year_invalid');
    }
    DateTime boundary(int y) {
      final last = DateTime.utc(y, configured.month + 1, 0).day;
      return DateTime.utc(y, configured.month, configured.day.clamp(1, last));
    }

    final start = boundary(year), next = boundary(year + 1);
    return [day(start), day(next.subtract(const Duration(days: 1))), day(next)];
  }

  Map<String, dynamic> review(String company, int year) {
    final c = store.get('company', company);
    if (c == null || !(c['local_only'] == true || c['local_only'] == 1)) {
      throw StateError('fiscal_review_local_company_required');
    }
    final currency = '${c['functional_currency'] ?? c['currency'] ?? ''}';
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(currency)) {
      throw StateError('fiscal_review_currency_required');
    }
    final policy = store.get('company_accounting_policy', company);
    final dates = range('${policy?['fiscal_starts_on'] ?? ''}', year);
    final start = date(dates[0]), next = date(dates[2]);
    final blockers = <String>{'annual_close_open_rollforward_not_UI_accepted'};
    if (!DateTime.now().toUtc().isAfter(next)) {
      blockers.add('fiscal_year_not_ended');
    }
    final accounts = <String, Map<String, dynamic>>{};
    for (final a in store.list('ledger_account')) {
      if ((a['_company'] ?? a['company_id']) != company) continue;
      final code = '${a['code'] ?? ''}';
      if (code.isEmpty || accounts.containsKey(code)) {
        throw StateError('fiscal_review_account_evidence_invalid');
      }
      accounts[code] = a;
    }
    final opening = <String, BigInt>{}, movement = <String, BigInt>{};
    final sources = <Map<String, dynamic>>[];
    final seen = <String>{};
    for (final e in store.list(StockBook.journalType)) {
      if (e['company_id'] != company) continue;
      final at = DateTime.tryParse('${e['booked_at']}')?.toUtc();
      if (at == null || e['currency'] != currency || e['lines'] is! List) {
        throw StateError('fiscal_review_journal_evidence_invalid');
      }
      if (!at.isBefore(next)) continue;
      final id = '${e['id'] ?? ''}';
      if (id.isEmpty ||
          !seen.add(id) ||
          e['immutable'] != true ||
          (e['status'] != null && e['status'] != 'posted')) {
        throw StateError('fiscal_review_journal_evidence_invalid');
      }
      var debit = BigInt.zero, credit = BigInt.zero;
      final target = at.isBefore(start) ? opening : movement;
      final lines = e['lines'] as List;
      if (lines.length < 2) {
        throw StateError('fiscal_review_journal_evidence_invalid');
      }
      for (final value in lines) {
        if (value is! Map) {
          throw StateError('fiscal_review_journal_evidence_invalid');
        }
        final code = '${value['account'] ?? ''}', a = accounts[code];
        final d = _number(value['debit']), cr = _number(value['credit']);
        if (a == null ||
            !(a['is_posting'] == true || a['is_posting'] == 1) ||
            d < BigInt.zero ||
            cr < BigInt.zero ||
            (d != BigInt.zero && cr != BigInt.zero)) {
          throw StateError('fiscal_review_journal_evidence_invalid');
        }
        debit += d;
        credit += cr;
        target[code] = (target[code] ?? BigInt.zero) + d - cr;
      }
      if (debit != credit ||
          _number(e['total_debit']) != debit ||
          _number(e['total_credit']) != credit) {
        throw StateError('fiscal_review_unbalanced_journal');
      }
      sources.add(e);
    }
    final rows = <Map<String, dynamic>>[];
    var net = BigInt.zero;
    for (final code in {...opening.keys, ...movement.keys}.toList()..sort()) {
      final type = '${accounts[code]!['account_type']}';
      if (![
        'asset',
        'liability',
        'equity',
        'revenue',
        'expense',
      ].contains(type)) {
        throw StateError('fiscal_review_account_evidence_invalid');
      }
      final before = opening[code] ?? BigInt.zero;
      final delta = movement[code] ?? BigInt.zero;
      if (type == 'revenue' || type == 'expense') net -= delta;
      rows.add({
        'account': code,
        'type': type,
        'opening_debit_minus_credit_minor': _safe(before),
        'movement_debit_minus_credit_minor': _safe(delta),
        'closing_debit_minus_credit_minor': _safe(before + delta),
      });
    }
    final balanceEvidence = FiscalBalanceEvidence.reconcile(rows);
    if (balanceEvidence['all_arithmetic_balanced'] != true) {
      blockers.add('fiscal_trial_balance_reconciliation_failed');
    }
    if ((balanceEvidence['prior_income_accounts_requiring_close_evidence']
            as List)
        .isNotEmpty) {
      blockers.add('prior_year_income_close_evidence_required');
    }
    final stockSources =
        store
            .list(StockBook.type)
            .where((row) => row['company_id'] == company)
            .toList()
          ..sort((a, b) => '${a['id']}'.compareTo('${b['id']}'));
    var stockVerified = false;
    try {
      var inventory = BigInt.zero;
      for (final row in rows) {
        if (accounts[row['account']]?['role'] == ChartRole.inventoryMain) {
          inventory += BigInt.from(
            row['closing_debit_minus_credit_minor'] as int,
          );
        }
      }
      FiscalStockEvidence.requireMatch(
        moves: stockSources,
        company: company,
        currency: currency,
        until: next,
        ledgerBalance: _safe(inventory),
      );
      stockVerified = true;
    } on StateError catch (e) {
      blockers.add('stock_position_review:${e.message}');
    }
    final periods = <Map<String, dynamic>>[];
    for (final type in ['fiscal_period', 'local_fiscal_period']) {
      for (final p in store.list(type)) {
        if ((p['company_id'] ?? p['_company']) != company) continue;
        final from = '${p['starts_on'] ?? p['startsOn'] ?? ''}';
        final to = '${p['ends_on'] ?? p['endsOn'] ?? ''}';
        final a = date(from), b = date(to);
        if (a.isAfter(b) || !['open', 'closed'].contains(p['status'])) {
          throw StateError('fiscal_review_period_evidence_invalid');
        }
        if (a.isBefore(next) && !b.isBefore(start)) periods.add(p);
      }
    }
    final positions = <Map<String, dynamic>>[];
    try {
      final engine = PurchasePostingEngine(store);
      final cash = engine.cashPositions(company);
      for (final v in (cash['positions'] as Map).values) {
        positions.add(Map<String, dynamic>.from(v as Map));
        if (v['unrealized_minor'] != 0) {
          blockers.add('cash_unrealized_rollforward_evidence_required');
        }
      }
    } on StateError catch (e) {
      blockers.add('cash_position_review:${e.message}');
    }
    // Non-netted supplier exposure: a zero FX control balance does not prove
    // that each supplier/invoice position has been carried into the new year.
    final supplierPositions = <Map<String, dynamic>>[];
    final engine = PurchasePostingEngine(store);
    for (final invoice in store.list(PurchasePostingEngine.invoiceType)) {
      if (invoice['company_id'] != company || invoice['cash'] != false) {
        continue;
      }
      try {
        final p = engine.supplierPosition(company, '${invoice['id']}');
        supplierPositions.add(p);
        if (p['foreign_minor'] != 0 && invoice['currency'] != currency) {
          blockers.add('supplier_foreign_year_end_position_review_required');
        }
      } on StateError catch (e) {
        blockers.add('supplier_position_review:${e.message}');
      }
    }
    sources.sort((a, b) => '${a['id']}'.compareTo('${b['id']}'));
    return {
      'contract': 'local_fiscal_readiness_v1',
      'company_id': company,
      'currency': currency,
      'starts_on': dates[0],
      'ends_on': dates[1],
      'next_starts_on': dates[2],
      'source_journal_count': sources.length,
      'source_fingerprint': sha256
          .convert(
            utf8.encode(
              jsonEncode({'journals': sources, 'stock': stockSources}),
            ),
          )
          .toString(),
      'stock_ledger_reconciled': stockVerified,
      'stock_source_count': stockSources.length,
      'source_fingerprint_contract': 'journals_and_stock_v2',
      'balances': rows,
      'balance_continuity_evidence': balanceEvidence,
      'configuration_fingerprint': sha256
          .convert(
            utf8.encode(
              jsonEncode({
                'policy': policy,
                'accounts': [
                  for (final code in accounts.keys.toList()..sort())
                    accounts[code],
                ],
              }),
            ),
          )
          .toString(),
      'period_net_income_minor': _safe(net),
      'overlapping_periods': periods,
      'current_cash_positions_not_historical_snapshot': positions,
      'current_supplier_positions_not_historical_snapshot': supplierPositions,
      'blockers': blockers.toList()..sort(),
      'opening_is_read_only_cumulative_balance_not_new_document': true,
      'annual_close_posted': false,
      'opening_document_posted': false,
      'FX_rollforward_accepted': false,
      'release_allowed': false,
      'historical_documents_modified': false,
    };
  }

  static BigInt _number(Object? value) {
    if (value is! int || value.abs() > 9007199254740991) {
      throw StateError('fiscal_review_amount_invalid');
    }
    return BigInt.from(value);
  }

  static int _safe(BigInt value) {
    if (value.abs() > BigInt.from(9007199254740991)) {
      throw StateError('fiscal_review_amount_overflow');
    }
    return value.toInt();
  }
}

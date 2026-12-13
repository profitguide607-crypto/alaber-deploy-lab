import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/database/local_journal_period.dart';
import 'supplier_fx_history.dart';
import '../accounting/default_chart_of_accounts.dart';
import '../accounting/local_journal.dart';
import '../accounting/local_cost_policy.dart';
import '../catalog/engine/catalog_stock.dart';

part 'purchase_posting_models.dart';
part 'purchase_posting_validation.dart';
part 'purchase_posting_invoice.dart';
part 'purchase_posting_return.dart';
part 'purchase_return_finance.dart';
part 'purchase_return_reclassification.dart';
part 'supplier_fx_reclassification.dart';
part 'purchase_return_finance_evidence.dart';
part 'purchase_cost_adjustments.dart';
part 'purchase_cost_evidence.dart';
part 'purchase_monetary_position.dart';
part 'purchase_monetary_plan.dart';
part 'purchase_monetary_posting.dart';
part 'foreign_cash_position.dart';
part 'foreign_cash_plan.dart';
part 'foreign_cash_posting.dart';
part 'foreign_cash_reversal.dart';
part 'foreign_cash_diagnostics.dart';
part 'supplier_foreign_cash.dart';
part 'purchase_foreign_cash.dart';

/// One functional-currency journal per document. Stock rows reference it;
/// they do not generate an additional inventory or fictional BASE journal.
class PurchasePostingEngine {
  PurchasePostingEngine(this.store);
  final LocalEntityStore store;
  static const invoiceType = 'purchase_invoice';
  static const supplierLedgerType = 'supplier_ledger_entry';
  static const returnType = 'purchase_return';
  static const contract = 'functional_purchase_v2';

  PurchaseAccounts accountsFor(String companyId) => PurchaseAccounts(
    inventory: _role(companyId, ChartRole.inventoryMain, 'asset'),
    inputTax: _role(companyId, ChartRole.taxPurchase, 'asset'),
    supplierPayable: _role(companyId, ChartRole.supplier1, 'liability'),
    cashOrBank: _optionalRole(companyId, ChartRole.cashDrawer, 'asset'),
  );

  Map<String, dynamic> previewSupplierAccount(String company, String code) {
    final base = _base(company);
    final row = _account(company, code, base, type: 'liability');
    return {...row, 'currency': base};
  }

  PurchasePosting previewInvoice({
    required String companyId,
    required String currency,
    required List<PurchaseLineInput> lines,
    required int rateMicro,
    bool cash = false,
    PurchaseAccounts? accounts,
    String? supplierId,
    String? paymentAccount,
    DateTime? at,
  }) {
    final when = (at ?? DateTime.now()).toUtc();
    final fx = _quote(companyId, currency, rateMicro, when);
    _validateLines(companyId, lines);
    final acc = accounts ?? accountsFor(companyId);
    final credit = cash
        ? (paymentAccount ?? acc.cashOrBank)
        : _supplierAccount(companyId, supplierId, acc.supplierPayable);
    _account(
      companyId,
      acc.inventory,
      fx['to_currency'] as String,
      type: 'asset',
    );
    _account(
      companyId,
      acc.inputTax,
      fx['to_currency'] as String,
      type: 'asset',
    );
    if (!cash) {
      _account(
        companyId,
        credit,
        fx['to_currency'] as String,
        type: 'liability',
      );
    }
    final snapshots = _snapshots(lines, fx);
    final net = _sum(snapshots, 'net_minor');
    final tax = _sum(snapshots, 'tax_minor');
    final inventory = _sum(snapshots, 'inventory_base_minor');
    final inputTax = _sum(snapshots, 'tax_base_minor');
    final originalTotal = _safe(BigInt.from(net) + BigInt.from(tax));
    final totalBase = _convert(originalTotal, fx);
    var before = 0;
    for (final line in snapshots) {
      final amount = _safe(
        BigInt.from(_integer(line['net_minor'])) +
            BigInt.from(_integer(line['tax_minor'])),
      );
      line['supplier_base_minor'] = _allocation(
        totalBase,
        before,
        amount,
        originalTotal,
      );
      before += amount;
    }
    final adjustments = _adjustments(
      company: companyId,
      currency: fx['to_currency'] as String,
      inventoryVariance: 0,
      rounding: _signed(
        BigInt.from(totalBase) - BigInt.from(inventory) - BigInt.from(inputTax),
      ),
    );
    final entry = JournalEntry(
      id: 'purchase:$companyId:preview',
      companyId: companyId,
      currency: fx['to_currency'] as String,
      memo: 'معاينة مشتريات — قيد وظيفي واحد',
      bookedAt: when,
      lines: [
        if (inventory > 0)
          JournalLine(account: acc.inventory, debit: inventory),
        if (inputTax > 0) JournalLine(account: acc.inputTax, debit: inputTax),
        JournalLine(account: credit, credit: totalBase),
        ..._adjustmentLines(adjustments),
      ],
    );
    _validateEntry(entry);
    if (cash) _paymentAccount(companyId, credit, entry.currency);
    final purchase = PurchasePosting(
      entry: entry,
      subtotal: net,
      tax: tax,
      total: originalTotal,
      adjustments: adjustments,
      totalBase: totalBase,
      exchange: fx,
      lines: snapshots,
    );
    return cash && currency != entry.currency
        ? _withForeignCash(purchase, companyId, currency, credit, when)
        : purchase;
  }

  int supplierBalance(String companyId, String supplierId, {String? currency}) {
    final rows = store
        .list(supplierLedgerType)
        .where(
          (r) => r['company_id'] == companyId && r['supplier_id'] == supplierId,
        )
        .toList();
    if (currency == null && rows.map((r) => r['currency']).toSet().length > 1) {
      throw StateError('currency_selection_required');
    }
    var balance = BigInt.zero;
    for (final row in rows) {
      if (currency != null && row['currency'] != currency) continue;
      balance +=
          BigInt.from(_integer(row['credit'])) -
          BigInt.from(_integer(row['debit']));
    }
    if (balance.abs() > BigInt.from(9007199254740991)) {
      throw StateError('purchase_amount_out_of_range');
    }
    return balance.toInt();
  }

  void _write(String type, String id, Map<String, dynamic> payload) {
    if (store.get(type, id) != null ||
        store.database.hasOutstandingSyncOperation(type, id)) {
      throw StateError('purchase_evidence_collision');
    }
    store.put(type: type, id: id, payload: payload);
    if (jsonEncode(store.get(type, id)) != jsonEncode(payload)) {
      throw StateError('purchase_atomic_write_not_persisted');
    }
  }

  void _journal(JournalEntry entry) {
    _validateEntry(entry);
    _write(StockBook.journalType, entry.id, {
      'id': entry.id,
      'company_id': entry.companyId,
      'currency': entry.currency,
      'memo': entry.memo,
      'booked_at': entry.bookedAt.toIso8601String(),
      'total_debit': entry.totalDebit,
      'total_credit': entry.totalCredit,
      'lines': [
        for (final line in entry.lines)
          {
            'account': line.account,
            'debit': line.debit,
            'credit': line.credit,
            'memo': line.memo,
          },
      ],
      'immutable': true,
      'posting_contract': contract,
    });
  }

  List<Map<String, dynamic>> _lines(Map<String, dynamic> row) {
    final raw = row['lines'];
    if (raw is! List || raw.any((r) => r is! Map)) {
      throw StateError('purchase_history_requires_review');
    }
    return raw.map((r) => Map<String, dynamic>.from(r as Map)).toList();
  }

  PurchasePosting _saved(Map<String, dynamic> row, String signature) {
    if (row['posting_contract'] != contract ||
        row['request_hash'] != signature) {
      throw StateError('purchase_idempotency_or_history_conflict');
    }
    final journal = store.get(StockBook.journalType, '${row['journal_id']}');
    if (journal == null ||
        journal['company_id'] != row['company_id'] ||
        journal['currency'] != row['functional_currency'] ||
        journal['posting_contract'] != contract ||
        journal['immutable'] != true ||
        journal['total_debit'] != row['journal_total_minor']) {
      throw StateError('purchase_history_requires_review');
    }
    final entry = JournalEntry(
      id: '${journal['id']}',
      companyId: '${row['company_id']}',
      currency: '${row['functional_currency']}',
      memo: '${journal['memo']}',
      bookedAt: DateTime.parse('${journal['booked_at']}'),
      lines: [
        for (final line in _lines(journal))
          JournalLine(
            account: '${line['account']}',
            debit: _integer(line['debit']),
            credit: _integer(line['credit']),
            memo: '${line['memo'] ?? ''}',
          ),
      ],
    );
    if (!entry.isBalanced ||
        entry.totalCredit != journal['total_credit'] ||
        entry.totalDebit != journal['total_debit']) {
      throw StateError('purchase_history_requires_review');
    }
    for (final line in _lines(row)) {
      final move = store.get(StockBook.type, '${line['stock_move_id']}');
      if (move == null ||
          move['document_journal_id'] != journal['id'] ||
          move['company_id'] != row['company_id'] ||
          move['warehouse_id'] != line['warehouse_id'] ||
          move['product_id'] != line['product_id'] ||
          move['quantity'] != line['quantity'] ||
          move['posting_contract'] != contract ||
          move['currency'] != row['functional_currency'] ||
          move['kind'] != (row['invoice_id'] == null ? 'receipt' : 'issue') ||
          move['signed_qty'] !=
              (row['invoice_id'] == null
                  ? _integer(line['quantity'])
                  : -_integer(line['quantity'])) ||
          move['total_cost_minor'] != line['inventory_base_minor']) {
        throw StateError('purchase_history_requires_review');
      }
    }
    _verifySavedCostBasis(row, entry);
    return PurchasePosting(
      entry: entry,
      subtotal: _integer(row['subtotal_minor']),
      tax: _integer(row['tax_minor']),
      total: _integer(row['total_minor']),
      totalBase: _integer(row['total_base_minor']),
      exchange: Map<String, dynamic>.from(row['exchange_snapshot'] as Map),
      lines: _lines(row),
      adjustments: row['cost_adjustments'] is Map
          ? Map<String, dynamic>.from(row['cost_adjustments'] as Map)
          : const {},
    );
  }
}

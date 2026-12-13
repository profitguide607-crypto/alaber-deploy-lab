part of 'purchase_posting.dart';

/// Evidence-backed invoice liability, never a balance guessed from an FX rate.
/// Foreign cash assets and cross-currency exchanges need their own source lots.
extension PurchaseMonetaryPosition on PurchasePostingEngine {
  static const eventType = 'purchase_monetary_event';
  static const monetaryContract = 'supplier_monetary_v1';

  Map<String, dynamic> supplierPosition(String company, String invoiceId) {
    final row = store.get(
      PurchasePostingEngine.invoiceType,
      '$company:$invoiceId',
    );
    if (row == null || row['cash'] != false || row['status'] != 'posted') {
      throw StateError('supplier_credit_invoice_required');
    }
    _saved(row, '${row['request_hash']}');
    final base = _base(company), control = '${row['payment_account']}';
    if (base != row['functional_currency']) {
      throw StateError('purchase_history_requires_review');
    }
    _account(company, control, base, type: 'liability');
    if (_supplierAccount(company, '${row['supplier_id']}', control) !=
        control) {
      throw StateError('supplier_position_history_requires_review');
    }
    _account(company, control, '${row['currency']}', type: 'liability');
    _initialSupplierEvidence(row, false);
    final expectedLedgerIds = <String>{'${row['journal_id']}'};
    var foreign = BigInt.from(_integer(row['total_minor']));
    var carrying = BigInt.from(_integer(row['total_base_minor']));
    var lastAt = DateTime.parse('${row['created_at']}').toUtc();
    final returns =
        store
            .list(PurchasePostingEngine.returnType)
            .where(
              (r) =>
                  r['company_id'] == company &&
                  r['invoice_id'] == invoiceId &&
                  !((r['cash_evidence'] as Map?)?['return_finance'] == true),
            )
            .toList()
          ..sort((a, b) => '${a['id']}'.compareTo('${b['id']}'));
    for (final returned in returns) {
      _saved(returned, '${returned['request_hash']}');
      _initialSupplierEvidence(returned, true);
      expectedLedgerIds.add('${returned['journal_id']}');
      if (returned['cash'] != false ||
          returned['supplier_id'] != row['supplier_id'] ||
          returned['currency'] != row['currency'] ||
          returned['functional_currency'] != base ||
          returned['payment_account'] != control) {
        throw StateError('supplier_position_history_requires_review');
      }
      foreign -= BigInt.from(_integer(returned['total_minor']));
      carrying -= BigInt.from(_integer(returned['total_base_minor']));
      final at = DateTime.parse('${returned['created_at']}').toUtc();
      if (at.isAfter(lastAt)) lastAt = at;
    }
    if (foreign == BigInt.zero && carrying != BigInt.zero) {
      throw StateError('supplier_position_history_requires_review');
    }
    var state = <String, dynamic>{
      'company_id': company,
      'invoice_id': invoiceId,
      'supplier_id': row['supplier_id'],
      'account_code': control,
      'currency': row['currency'],
      'functional_currency': base,
      'foreign_minor': _safe(foreign),
      'carrying_base_minor': _safe(carrying),
      'sequence': 0,
      'last_at': lastAt.toIso8601String(),
      'basis_hash': _monetaryHash([row, returns]),
    };
    final events =
        store
            .list(eventType)
            .where(
              (r) => r['company_id'] == company && r['invoice_id'] == invoiceId,
            )
            .toList()
          ..sort(
            (a, b) =>
                _integer(a['sequence']).compareTo(_integer(b['sequence'])),
          );
    for (final event in events) {
      if (!expectedLedgerIds.add('${event['id']}')) {
        throw StateError('supplier_position_history_requires_review');
      }
      if (event['posting_contract'] != monetaryContract ||
          event['immutable'] != true ||
          event['before_hash'] != _monetaryHash(state) ||
          event['sequence'] != _integer(state['sequence']) + 1 ||
          '${event['created_by'] ?? ''}'.isEmpty ||
          '${event['reason'] ?? ''}'.trim().length < 10) {
        throw StateError('supplier_position_history_requires_review');
      }
      final at = DateTime.parse('${event['at']}').toUtc();
      final quote = Map<String, dynamic>.from(
        event['exchange_snapshot'] as Map,
      );
      final plan = _monetaryPlan(
        state,
        '${event['kind']}',
        _integer(event['foreign_minor']),
        quote,
        '${event['payment_account'] ?? ''}',
        at,
        fxCode: '${event['fx_account_code']}',
        supplierReclassification:
            event['supplier_settlement_reclassification_v1'] is Map
            ? Map<String, dynamic>.from(
                event['supplier_settlement_reclassification_v1'] as Map,
              )
            : null,
        returnBasis: event['return_basis'] is Map
            ? Map<String, dynamic>.from(event['return_basis'] as Map)
            : null,
        cashBefore: event['cash_before_state'] is Map
            ? Map<String, dynamic>.from(event['cash_before_state'] as Map)
            : null,
      );
      final expected = _monetaryJournal(plan, '${event['journal_id']}');
      final actual = store.get(StockBook.journalType, '${event['journal_id']}');
      final ledger = store.get(
        PurchasePostingEngine.supplierLedgerType,
        '${event['id']}',
      );
      if (ledger == null ||
          _monetaryHash(ledger) != event['supplier_ledger_hash'] ||
          _monetaryHash(plan) != event['plan_hash'] ||
          actual == null ||
          _monetaryHash(actual) != _monetaryHash(expected)) {
        throw StateError('supplier_position_history_requires_review');
      }
      state = _afterMonetary(state, plan, '${event['id']}');
    }
    final relatedLedger = store
        .list(PurchasePostingEngine.supplierLedgerType)
        .where(
          (r) => r['company_id'] == company && r['invoice_id'] == invoiceId,
        )
        .toList();
    if (relatedLedger.length != expectedLedgerIds.length ||
        relatedLedger.any((r) => !expectedLedgerIds.contains('${r['id']}'))) {
      throw StateError('supplier_position_history_requires_review');
    }
    _supplierControlReconciled(company, control, base);
    if (events.any(
      (e) =>
          e['kind'] == 'settlement_foreign' || e['kind'] == 'purchase_return',
    )) {
      cashPositions(
        company,
      ); // Independent shared-journal cash chain validation.
    }
    return state;
  }

  String _monetaryHash(Object value) {
    Object? canonical(Object? item) {
      if (item is Map) {
        final keys = item.keys.cast<String>().toList()..sort();
        return {for (final key in keys) key: canonical(item[key])};
      }
      if (item is List) return item.map(canonical).toList();
      return item;
    }

    return sha256.convert(utf8.encode(jsonEncode(canonical(value)))).toString();
  }

  void _initialSupplierEvidence(Map<String, dynamic> row, bool returned) {
    final ledger = store.get(
      PurchasePostingEngine.supplierLedgerType,
      '${row['journal_id']}',
    );
    if (ledger == null ||
        ledger['id'] != row['journal_id'] ||
        ledger['journal_id'] != row['journal_id'] ||
        ledger['company_id'] != row['company_id'] ||
        ledger['supplier_id'] != row['supplier_id'] ||
        ledger['invoice_id'] != (returned ? row['invoice_id'] : row['id']) ||
        ledger['account_code'] != row['payment_account'] ||
        ledger['currency'] != row['currency'] ||
        ledger['functional_currency'] != row['functional_currency'] ||
        ledger['posting_contract'] != PurchasePostingEngine.contract ||
        ledger['debit'] != (returned ? row['total_minor'] : 0) ||
        ledger['credit'] != (returned ? 0 : row['total_minor']) ||
        ledger['base_debit'] != (returned ? row['total_base_minor'] : 0) ||
        ledger['base_credit'] != (returned ? 0 : row['total_base_minor'])) {
      throw StateError('supplier_position_history_requires_review');
    }
  }

  Map<String, dynamic> _afterMonetary(
    Map<String, dynamic> before,
    Map<String, dynamic> plan,
    String id,
  ) => {
    ...before,
    'foreign_minor': plan['remaining_foreign_minor'],
    'carrying_base_minor': plan['remaining_carrying_minor'],
    'sequence': _integer(before['sequence']) + 1,
    'last_at': plan['at'],
    'basis_hash': _monetaryHash([before['basis_hash'], id, plan]),
  };

  /// Reconcile the whole supplier control, not just the chosen invoice slice.
  void _supplierControlReconciled(String company, String code, String base) {
    var subledger = BigInt.zero;
    for (final r in store.list(PurchasePostingEngine.supplierLedgerType)) {
      if (r['company_id'] != company || r['account_code'] != code) continue;
      if (r['posting_contract'] != PurchasePostingEngine.contract ||
          r['functional_currency'] != base) {
        throw StateError('supplier_control_reconciliation_required');
      }
      final amount =
          BigInt.from(_integer(r['base_credit'])) -
          BigInt.from(_integer(r['base_debit']));
      final journal = store.get(StockBook.journalType, '${r['journal_id']}');
      if (journal == null ||
          _journalAccountBalance(journal, company, code, base) != -amount) {
        throw StateError('supplier_control_reconciliation_required');
      }
      subledger += amount;
    }
    if (_accountBalance(company, code, base) != -subledger) {
      throw StateError('supplier_control_reconciliation_required');
    }
  }

  BigInt _accountBalance(
    String company,
    String code,
    String base, {
    DateTime? asOf,
  }) {
    var value = BigInt.zero;
    for (final j in store.list(StockBook.journalType)) {
      if (j['company_id'] != company) continue;
      if (_lines(j).any((l) => l['account'] == code)) {
        final booked = DateTime.tryParse('${j['booked_at']}')?.toUtc();
        if (booked == null ||
            booked.isAfter(DateTime.now().toUtc()) ||
            (asOf != null && booked.isAfter(asOf))) {
          throw StateError('monetary_cash_chronology_requires_review');
        }
        value += _journalAccountBalance(j, company, code, base);
      }
    }
    return value;
  }

  BigInt _journalAccountBalance(
    Map<String, dynamic> j,
    String company,
    String code,
    String base,
  ) {
    if (j['immutable'] != true ||
        j['company_id'] != company ||
        j['currency'] != base) {
      throw StateError('monetary_journal_evidence_required');
    }
    var debit = BigInt.zero, credit = BigInt.zero, value = BigInt.zero;
    for (final l in _lines(j)) {
      final d = BigInt.from(_integer(l['debit'])),
          c = BigInt.from(_integer(l['credit']));
      if (d > BigInt.zero && c > BigInt.zero) {
        throw StateError('monetary_journal_evidence_required');
      }
      debit += d;
      credit += c;
      if (l['account'] == code) value += d - c;
    }
    if (debit != credit ||
        debit != BigInt.from(_integer(j['total_debit'])) ||
        credit != BigInt.from(_integer(j['total_credit']))) {
      throw StateError('monetary_journal_evidence_required');
    }
    return value;
  }
}

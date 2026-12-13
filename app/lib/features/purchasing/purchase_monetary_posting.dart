part of 'purchase_posting.dart';

extension PurchaseMonetaryPosting on PurchasePostingEngine {
  Map<String, dynamic> previewMonetary({
    required String company,
    required String invoiceId,
    required String kind,
    required int foreignMinor,
    required int rateMicro,
    required DateTime at,
    String paymentAccount = '',
  }) {
    final state = supplierPosition(company, invoiceId);
    final when = at.toUtc();
    final quote = _quote(company, '${state['currency']}', rateMicro, when);
    final plan = _monetaryPlan(
      state,
      kind,
      foreignMinor,
      quote,
      paymentAccount,
      when,
      cashBefore: kind == 'settlement_foreign' ? cashPositions(company) : null,
      supplierReclassification: kind.startsWith('settlement')
          ? _returnReclassificationBasis(state, foreignMinor, when)
          : null,
    );
    if (kind == 'settlement' &&
        cashAvailable(
              cashPositions(company),
              paymentAccount,
              '${state['functional_currency']}',
              when,
            ) <
            _integer(plan['converted_minor'])) {
      throw StateError('functional_cash_insufficient_or_unproven');
    }
    return {...plan, 'financial_fingerprint': _monetaryHash(plan)};
  }

  Map<String, dynamic> postMonetary({
    required String company,
    required String invoiceId,
    required String operationId,
    required String actor,
    required String reason,
    required Map<String, dynamic> reviewed,
  }) => store.database.transaction(() {
    if (operationId.isEmpty ||
        operationId.length > 160 ||
        actor.isEmpty ||
        reason.trim().length < 10 ||
        reason.length > 1000 ||
        reviewed['company_id'] != company ||
        reviewed['invoice_id'] != invoiceId) {
      throw StateError('monetary_identity_or_reason_required');
    }
    final key = 'monetary:$company:$operationId';
    final requestHash = _monetaryHash([
      company,
      invoiceId,
      actor,
      reason.trim(),
      reviewed,
    ]);
    final old = store.get(PurchaseMonetaryPosition.eventType, key);
    if (old != null) {
      if (old['request_hash'] != requestHash) {
        throw StateError('monetary_idempotency_conflict');
      }
      supplierPosition(
        company,
        invoiceId,
      ); // Verify stored evidence, not current rates.
      return old;
    }
    final quote = Map<String, dynamic>.from(
      reviewed['exchange_snapshot'] as Map,
    );
    final current = previewMonetary(
      company: company,
      invoiceId: invoiceId,
      kind: '${reviewed['kind']}',
      foreignMinor: _integer(reviewed['foreign_minor']),
      rateMicro: _integer(quote['rate_micro_display']),
      at: DateTime.parse('${reviewed['at']}'),
      paymentAccount: '${reviewed['payment_account']}',
    );
    if (_monetaryHash(current) != _monetaryHash(reviewed)) {
      throw StateError('purchase_reviewed_basis_changed');
    }
    final state = supplierPosition(company, invoiceId);
    final cashBefore = current['kind'] == 'settlement_foreign'
        ? cashPositions(company)
        : null;
    final plan = Map<String, dynamic>.from(current)
      ..remove('financial_fingerprint');
    final journal = _monetaryJournal(plan, key);
    _write(StockBook.journalType, key, journal);
    final settlement = '${plan['kind']}'.startsWith('settlement');
    final released = _integer(plan['released_carrying_minor']);
    final difference = _signed(BigInt.from(plan['fx_difference_minor'] as int));
    final baseDebit = settlement
        ? released
        : (difference < 0 ? -difference : 0);
    final baseCredit = settlement ? 0 : (difference > 0 ? difference : 0);
    final ledger = <String, dynamic>{
      'id': key,
      'company_id': company,
      'supplier_id': state['supplier_id'],
      'invoice_id': invoiceId,
      'monetary_operation_id': key,
      'kind': plan['kind'],
      'journal_id': key,
      'account_code': state['account_code'],
      'currency': state['currency'],
      'functional_currency': state['functional_currency'],
      'debit': settlement ? plan['foreign_minor'] : 0,
      'credit': 0,
      'base_debit': baseDebit,
      'base_credit': baseCredit,
      'at': plan['at'],
      'posting_contract': PurchasePostingEngine.contract,
    };
    _write(PurchasePostingEngine.supplierLedgerType, key, ledger);
    final event = <String, dynamic>{
      ...plan,
      'cash_before_state': ?cashBefore,
      'id': key,
      'journal_id': key,
      'sequence': _integer(state['sequence']) + 1,
      'before_hash': _monetaryHash(state),
      'plan_hash': _monetaryHash(plan),
      'supplier_ledger_hash': _monetaryHash(ledger),
      'created_by': actor,
      'reason': reason.trim(),
      'request_hash': requestHash,
      'immutable': true,
      'posting_contract': PurchaseMonetaryPosition.monetaryContract,
    };
    _write(PurchaseMonetaryPosition.eventType, key, event);
    if (cashBefore != null) {
      _writeSupplierCashEvent(plan, cashBefore, key, actor, reason);
      final afterCash = cashPositions(company);
      cashAvailable(
        afterCash,
        '${plan['payment_account']}',
        '${plan['functional_currency']}',
        DateTime.parse('${plan['at']}'),
      );
    }
    _write('audit_event', key, {
      'company_id': company,
      'actor_id': actor,
      'document_id': invoiceId,
      'action': 'supplier_monetary_${plan['kind']}',
      'journal_id': key,
      'reason': reason.trim(),
      'at': plan['at'],
    });
    final after = supplierPosition(company, invoiceId);
    if (after['foreign_minor'] != plan['remaining_foreign_minor'] ||
        after['carrying_base_minor'] != plan['remaining_carrying_minor']) {
      throw StateError('supplier_position_history_requires_review');
    }
    return event;
  });
}

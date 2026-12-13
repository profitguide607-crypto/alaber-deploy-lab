part of 'purchase_posting.dart';

extension ForeignCashPosting on PurchasePostingEngine {
  Map<String, dynamic> previewCash({
    required String company,
    required String kind,
    required String fromAccount,
    required String fromCurrency,
    required int fromMinor,
    required String toAccount,
    required String toCurrency,
    required int toMinor,
    required int toRateMicro,
    required DateTime at,
  }) {
    final when = at.toUtc();
    final trace = <String, dynamic>{
      'request': {
        'company_id': company,
        'kind': kind,
        'from_account': fromAccount,
        'from_currency': fromCurrency,
        'from_minor': fromMinor,
        'to_account': toAccount,
        'to_currency': toCurrency,
        'to_minor': toMinor,
        'to_rate_micro': toRateMicro,
        'at': when.toIso8601String(),
      },
      'stage': 'position_history',
      'validation_passed': false,
      'journal_written': false,
      'cash_event_written': false,
    };
    try {
      final state = cashPositions(company);
      trace['stage'] = 'approved_exchange_rate';
      final quoteCurrency = kind == 'exchange' ? toCurrency : fromCurrency;
      final quote = _quote(company, quoteCurrency, toRateMicro, when);
      trace['exchange_snapshot'] = quote;
      final request = <String, dynamic>{
        'kind': kind,
        'from_account': fromAccount,
        'from_currency': fromCurrency,
        'from_minor': fromMinor,
        'to_account': toAccount,
        'to_currency': toCurrency,
        'to_minor': toMinor,
        'to_quote': quote,
        'at': when.toIso8601String(),
      };
      trace['stage'] = 'accounts_and_journal_plan';
      final plan = _cashPlan(state, request);
      trace['stage'] = 'source_funds';
      if (kind != 'revaluation') {
        final funds = cashFundsEvidence(state, fromAccount, fromCurrency, when);
        trace['funds'] = funds;
        if (funds['evidence_valid'] != true) {
          throw StateError('cash_functional_residual_reconciliation_required');
        }
        if (fromMinor > cashAvailable(state, fromAccount, fromCurrency, when)) {
          throw StateError('cash_funds_insufficient');
        }
      }
      trace['stage'] = 'nonnegative_remaining_positions';
      _afterCash(state, plan, 'preview');
      trace['stage'] = 'validated';
      trace['validation_passed'] = true;
      return {
        ...plan,
        'financial_fingerprint': _monetaryHash(plan),
        'validation_evidence': trace,
      };
    } on StateError catch (error) {
      trace['error_code'] = error.message;
      throw CashPreviewRejection(error.message, trace);
    }
  }

  Map<String, dynamic> postCash({
    required String company,
    required String actor,
    required String operationId,
    required String reference,
    required String reason,
    required Map<String, dynamic> reviewed,
  }) => store.database.transaction(() {
    if (operationId.isEmpty ||
        operationId.length > 160 ||
        actor.isEmpty ||
        reference.trim().isEmpty ||
        reference.length > 200 ||
        reason.trim().length < 10 ||
        reason.length > 1000 ||
        reviewed['company_id'] != company) {
      throw StateError('cash_identity_reference_reason_required');
    }
    final key = 'cash:$company:$operationId';
    final hash = _monetaryHash([
      company,
      actor,
      reference.trim(),
      reason.trim(),
      reviewed,
    ]);
    final old = store.get(ForeignCashPosition.eventType, key);
    if (old != null) {
      if (old['request_hash'] != hash) {
        throw StateError('cash_idempotency_conflict');
      }
      cashPositions(company);
      return old;
    }
    final input = Map<String, dynamic>.from(reviewed['request'] as Map);
    final quote = input['to_quote'] is Map
        ? Map<String, dynamic>.from(input['to_quote'] as Map)
        : <String, dynamic>{};
    final plan = input['kind'] == 'reversal'
        ? previewCashReversal(company, DateTime.parse('${input['at']}'))
        : previewCash(
            company: company,
            kind: '${input['kind']}',
            fromAccount: '${input['from_account']}',
            fromCurrency: '${input['from_currency']}',
            fromMinor: _integer(input['from_minor']),
            toAccount: '${input['to_account']}',
            toCurrency: '${input['to_currency']}',
            toMinor: _integer(input['to_minor']),
            toRateMicro: _integer(quote['rate_micro_display']),
            at: DateTime.parse('${input['at']}'),
          );
    if (_monetaryHash(plan) != _monetaryHash(reviewed)) {
      throw StateError('purchase_reviewed_basis_changed');
    }
    final state = cashPositions(company);
    final frozen = Map<String, dynamic>.from(plan)
      ..remove('financial_fingerprint')
      ..remove('validation_evidence');
    _write(StockBook.journalType, key, _cashJournal(frozen, key));
    final event = <String, dynamic>{
      ...frozen,
      'id': key,
      'sequence': _integer(state['sequence']) + 1,
      'before_hash': _monetaryHash(state),
      'plan_hash': _monetaryHash(frozen),
      'created_by': actor,
      'reference': reference.trim(),
      'reason': reason.trim(),
      'request_hash': hash,
      'immutable': true,
      'posting_contract': ForeignCashPosition.contract,
    };
    _write(ForeignCashPosition.eventType, key, event);
    _write('audit_event', key, {
      'company_id': company,
      'actor_id': actor,
      'action': 'foreign_cash_${input['kind']}',
      'journal_id': key,
      'reference': reference.trim(),
      'reason': reason.trim(),
      'at': plan['at'],
    });
    final after = cashPositions(company);
    // Each account's unattributed functional residual must remain nonnegative.
    for (final account
        in (frozen['cash_legs'] as List)
            .cast<Map>()
            .map((l) => '${l['account']}')
            .toSet()) {
      cashAvailable(
        after,
        account,
        '${after['functional_currency']}',
        DateTime.parse('${plan['at']}'),
      );
    }
    return event;
  });
}

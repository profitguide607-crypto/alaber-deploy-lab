part of 'purchase_posting.dart';

extension _ForeignCashPlan on PurchasePostingEngine {
  Map<String, dynamic> _cashPlan(
    Map<String, dynamic> state,
    Map<String, dynamic> request,
  ) {
    final company = '${state['company_id']}',
        base = '${state['functional_currency']}';
    final at = DateTime.parse('${request['at']}').toUtc(),
        kind = '${request['kind']}';
    if (at.isAfter(DateTime.now().toUtc()) ||
        (state['last_at'] != null &&
            at.isBefore(DateTime.parse('${state['last_at']}')))) {
      throw StateError('cash_operation_chronology_invalid');
    }
    if (kind == 'purchase_return') {
      return _returnFinancePlan(
        request['liability_before'] is Map
            ? Map<String, dynamic>.from(request['liability_before'] as Map)
            : null,
        state,
        Map<String, dynamic>.from(request['basis'] as Map),
      );
    }
    if (kind == 'reversal') return _cashReversal(state, request, at);
    if (kind == 'purchase_cash') return _cashPurchasePlan(state, request, at);
    if (kind == 'supplier_settlement') {
      return _supplierForeignPlan(
        Map<String, dynamic>.from(request['supplier_before'] as Map),
        state,
        _integer(request['from_minor']),
        Map<String, dynamic>.from(request['to_quote'] as Map),
        '${request['from_account']}',
        at,
        supplierReclassification:
            request['supplier_settlement_reclassification_v1'] is Map
            ? Map<String, dynamic>.from(
                request['supplier_settlement_reclassification_v1'] as Map,
              )
            : null,
      );
    }
    final from = '${request['from_account']}',
        currency = '${request['from_currency']}';
    final amount = _integer(request['from_minor']);
    _cashAccount(company, from, currency, base);
    final legs = <Map<String, dynamic>>[], lines = <JournalLine>[];
    var fx = 0, fxAccount = '';
    var reclassified = 0;
    if (kind == 'revaluation') {
      if (currency == base) throw StateError('cash_foreign_currency_required');
      final row = _cashRow(state, from, currency);
      if ((row['unrealized_minor'] as int? ?? 0) != 0 &&
          row['unrealized_year'] != _cashFiscalYear(company, at)) {
        throw StateError('cash_prior_year_unrealized_requires_rollforward');
      }
      if (amount <= 0 || amount != row['quantity_minor']) {
        throw StateError('cash_amount_invalid');
      }
      final quote = Map<String, dynamic>.from(request['to_quote'] as Map);
      _cashQuoteEvidence(quote, currency, base, at);
      final target = _convert(amount, quote),
          old = _integer(row['carrying_minor']);
      fx = _signed(BigInt.from(target) - BigInt.from(old));
      if (fx == 0) throw StateError('revaluation_has_no_difference');
      fxAccount = _dedicatedFx(company, ChartRole.fxUnrealized, base);
      legs.add({
        'account': from,
        'currency': currency,
        'quantity_delta': 0,
        'carrying_delta': fx,
        'unrealized_delta': fx,
        'unrealized_year': _cashFiscalYear(company, at),
      });
      lines.add(
        JournalLine(
          account: from,
          debit: fx > 0 ? fx : 0,
          credit: fx < 0 ? -fx : 0,
        ),
      );
    } else if (kind == 'exchange' || kind == 'disbursement') {
      final released = _cashRelease(state, from, currency, amount);
      final source = _cashRow(state, from, currency);
      final priorUnrealized = source['unrealized_minor'] as int? ?? 0;
      var releasedUnrealized = 0;
      if (priorUnrealized != 0) {
        if (source['unrealized_year'] != _cashFiscalYear(company, at)) {
          throw StateError('cash_prior_year_unrealized_requires_rollforward');
        }
        releasedUnrealized = amount == source['quantity_minor']
            ? priorUnrealized
            : _signed(
                BigInt.from(priorUnrealized) *
                    BigInt.from(amount) ~/
                    BigInt.from(source['quantity_minor'] as int),
              );
      }
      reclassified = releasedUnrealized;
      legs.add({
        'account': from,
        'currency': currency,
        'quantity_delta': -amount,
        'carrying_delta': -released,
        'unrealized_delta': -releasedUnrealized,
        'unrealized_year': source['unrealized_year'],
      });
      if (released > 0) lines.add(JournalLine(account: from, credit: released));
      if (kind == 'exchange') {
        final to = '${request['to_account']}',
            toCurrency = '${request['to_currency']}';
        final received = _integer(request['to_minor']);
        _cashAccount(company, to, toCurrency, base);
        if (received <= 0 ||
            (from == to && currency == toCurrency) ||
            (currency == toCurrency && received != amount)) {
          throw StateError('cash_exchange_input_invalid');
        }
        final quote = Map<String, dynamic>.from(request['to_quote'] as Map);
        _cashQuoteEvidence(quote, toCurrency, base, at);
        final target = currency == toCurrency
            ? released
            : currency == base
            ? amount
            : _convert(received, quote);
        if (target <= 0) throw StateError('cash_exchange_value_invalid');
        legs.add({
          'account': to,
          'currency': toCurrency,
          'quantity_delta': received,
          'carrying_delta': target,
          'unrealized_delta': currency == toCurrency ? releasedUnrealized : 0,
          'unrealized_year': currency == toCurrency
              ? source['unrealized_year']
              : null,
        });
        lines.add(JournalLine(account: to, debit: target));
        fx = _signed(BigInt.from(target) - BigInt.from(released));
        if (currency == toCurrency) reclassified = 0;
      } else {
        final quote = Map<String, dynamic>.from(request['to_quote'] as Map);
        _cashQuoteEvidence(quote, currency, base, at);
        final value = _convert(amount, quote),
            counterparty = '${request['to_account']}';
        final account = _account(company, counterparty, base);
        // Supplier/stock disbursements use their document workflows, not this
        // general expense voucher. Prevent an unlinked control-account entry.
        final purpose = '${account['role'] ?? ''}';
        if (account['account_type'] != 'expense' ||
            (purpose.isNotEmpty && !purpose.startsWith('opex_')) ||
            LocalCostPolicy.purposes.keys.any(
              (key) =>
                  LocalCostPolicy(store, company).policy[key] == account['id'],
            )) {
          throw StateError('cash_expense_account_required');
        }
        if (value <= 0 || counterparty == from) {
          throw StateError('cash_exchange_value_invalid');
        }
        lines.add(JournalLine(account: counterparty, debit: value));
        fx = _signed(BigInt.from(value) - BigInt.from(released));
      }
      if (fx != 0) {
        fxAccount = _dedicatedFx(company, ChartRole.fxRealized, base);
      }
    } else {
      throw StateError('cash_operation_kind_invalid');
    }
    if (fx != 0) {
      lines.add(
        JournalLine(
          account: fxAccount,
          debit: fx < 0 ? -fx : 0,
          credit: fx > 0 ? fx : 0,
          memo: kind == 'revaluation'
              ? 'فرق غير محقق لمركز نقدي أجنبي'
              : 'فرق محقق عن دفترية النقد المصروف',
        ),
      );
    }
    if (reclassified != 0) {
      final unrealizedAccount = _dedicatedFx(
        company,
        ChartRole.fxUnrealized,
        base,
      );
      final realizedAccount = _dedicatedFx(company, ChartRole.fxRealized, base);
      lines.addAll([
        JournalLine(
          account: unrealizedAccount,
          debit: reclassified > 0 ? reclassified : 0,
          credit: reclassified < 0 ? -reclassified : 0,
          memo: 'إعادة تصنيف فرق مثبت سابقاً لنفس السنة فقط',
        ),
        JournalLine(
          account: realizedAccount,
          debit: reclassified < 0 ? -reclassified : 0,
          credit: reclassified > 0 ? reclassified : 0,
          memo: 'الجزء المحقق من فرق سابق دون تغيير مجموع الربح',
        ),
      ]);
    }
    final entry = JournalEntry(
      id: 'cash-preview',
      companyId: company,
      currency: base,
      memo: 'معالجة نقد أجنبي',
      lines: lines,
      bookedAt: at,
    );
    _validateEntry(entry);
    return {
      'request': request,
      'company_id': company,
      'functional_currency': base,
      'kind': kind,
      'at': at.toIso8601String(),
      'before_hash': _monetaryHash(state),
      'cash_legs': legs,
      'fx_gain_minor': fx,
      'reclassified_gain_minor': reclassified,
      'fx_account_code': fxAccount,
      'total_debit': entry.totalDebit,
      'total_credit': entry.totalCredit,
      'lines': [
        for (final line in lines)
          {
            'account': line.account,
            'debit': line.debit,
            'credit': line.credit,
            'memo': line.memo,
          },
      ],
    };
  }

  void _cashQuoteEvidence(
    Map<String, dynamic> quote,
    String currency,
    String base,
    DateTime at,
  ) {
    if (quote['from_currency'] != currency ||
        quote['to_currency'] != base ||
        quote['from_minor_unit'] != _digits(currency) ||
        quote['to_minor_unit'] != _digits(base) ||
        quote['as_of'] != at.toIso8601String() ||
        (currency != base && '${quote['source_rate_id'] ?? ''}'.isEmpty)) {
      throw StateError('cash_quote_evidence_invalid');
    }
  }

  Map<String, dynamic> _cashJournal(Map<String, dynamic> plan, String id) =>
      plan['kind'] == 'purchase_return'
      ? _returnFinanceJournal(plan, id)
      : plan['kind'] == 'settlement_foreign'
      ? _monetaryJournal(plan, id)
      : {
          'id': id,
          'company_id': plan['company_id'],
          'currency': plan['functional_currency'],
          'memo': plan['kind'] == 'purchase_cash'
              ? 'فاتورة مشتريات ${id.split(':').last}'
              : 'نقد أجنبي: ${plan['kind']}',
          'booked_at': plan['at'],
          'total_debit': plan['total_debit'],
          'total_credit': plan['total_credit'],
          'lines': plan['lines'],
          'immutable': true,
          'posting_contract': plan['kind'] == 'purchase_cash'
              ? PurchasePostingEngine.contract
              : ForeignCashPosition.contract,
        };
}

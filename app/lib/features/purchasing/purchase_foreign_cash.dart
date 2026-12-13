part of 'purchase_posting.dart';

/// Direct cash purchase: one inventory/tax/cash journal, no supplier liability.
extension _PurchaseForeignCash on PurchasePostingEngine {
  Map<String, dynamic> _cashPurchasePlan(
    Map<String, dynamic> state,
    Map<String, dynamic> request,
    DateTime at,
  ) {
    final company = '${state['company_id']}',
        base = '${state['functional_currency']}',
        currency = '${request['from_currency']}',
        payment = '${request['from_account']}';
    final quantity = _integer(request['from_minor']);
    final quote = Map<String, dynamic>.from(request['to_quote'] as Map);
    _cashQuoteEvidence(quote, currency, base, at);
    if (currency == base || quantity <= 0) {
      throw StateError('purchase_foreign_cash_scope_invalid');
    }
    _cashAccount(company, payment, currency, base);
    if (cashAvailable(state, payment, currency, at) < quantity) {
      throw StateError('foreign_cash_insufficient');
    }
    final spot = _convert(quantity, quote);
    final released = _cashRelease(state, payment, currency, quantity);
    final gain = _signed(BigInt.from(spot) - BigInt.from(released));
    final source = _cashRow(state, payment, currency);
    final unrealized = source['unrealized_minor'] as int? ?? 0;
    if (unrealized != 0 &&
        source['unrealized_year'] != _cashFiscalYear(company, at)) {
      throw StateError('cash_prior_year_unrealized_requires_rollforward');
    }
    final reclassified = quantity == source['quantity_minor']
        ? unrealized
        : _signed(
            BigInt.from(unrealized) *
                BigInt.from(quantity) ~/
                BigInt.from(source['quantity_minor'] as int),
          );
    final lines = <JournalLine>[];
    final original = (request['purchase_lines'] as List).cast<Map>();
    var creditCount = 0;
    for (final line in original) {
      final code = '${line['account']}',
          debit = _integer(line['debit']),
          credit = _integer(line['credit']);
      if (code == payment) {
        if (debit != 0 || credit != spot) {
          throw StateError('purchase_foreign_cash_basis_invalid');
        }
        creditCount++;
        lines.add(JournalLine(account: code, credit: released));
      } else {
        _account(company, code, base);
        lines.add(
          JournalLine(
            account: code,
            debit: debit,
            credit: credit,
            memo: '${line['memo'] ?? ''}',
          ),
        );
      }
    }
    if (creditCount != 1) {
      throw StateError('purchase_foreign_cash_basis_invalid');
    }
    final fxLines = <JournalLine>[
      if (gain != 0)
        JournalLine(
          account: _dedicatedFx(company, ChartRole.fxRealized, base),
          debit: gain < 0 ? -gain : 0,
          credit: gain > 0 ? gain : 0,
          memo: 'فرق تحرير دفترية النقد لشراء نقدي مباشر',
        ),
      if (reclassified != 0) ...[
        JournalLine(
          account: _dedicatedFx(company, ChartRole.fxUnrealized, base),
          debit: reclassified > 0 ? reclassified : 0,
          credit: reclassified < 0 ? -reclassified : 0,
          memo: 'تحرير غير المحقق للنقد المدفوع للشراء',
        ),
        JournalLine(
          account: _dedicatedFx(company, ChartRole.fxRealized, base),
          debit: reclassified < 0 ? -reclassified : 0,
          credit: reclassified > 0 ? reclassified : 0,
          memo: 'إعادة تصنيف جزء النقد المدفوع للشراء',
        ),
      ],
    ];
    lines.addAll(fxLines);
    final entry = JournalEntry(
      id: 'preview',
      companyId: company,
      currency: base,
      memo: 'شراء نقدي أجنبي مباشر',
      lines: lines,
      bookedAt: at,
    );
    _validateEntry(entry);
    Map<String, dynamic> encoded(JournalLine l) => {
      'account': l.account,
      'debit': l.debit,
      'credit': l.credit,
      'memo': l.memo,
    };
    return {
      'request': request,
      'company_id': company,
      'functional_currency': base,
      'kind': 'purchase_cash',
      'at': at.toIso8601String(),
      'before_hash': _monetaryHash(state),
      'spot_minor': spot,
      'released_carrying_minor': released,
      'fx_gain_minor': gain,
      'reclassified_gain_minor': reclassified,
      'cash_legs': [
        {
          'account': payment,
          'currency': currency,
          'quantity_delta': -quantity,
          'carrying_delta': -released,
          'unrealized_delta': -reclassified,
          'unrealized_year': source['unrealized_year'],
        },
      ],
      'fx_lines': [for (final l in fxLines) encoded(l)],
      'lines': [for (final l in lines) encoded(l)],
      'total_debit': entry.totalDebit,
      'total_credit': entry.totalCredit,
    };
  }

  PurchasePosting _withForeignCash(
    PurchasePosting purchase,
    String company,
    String currency,
    String payment,
    DateTime at,
  ) {
    final before = cashPositions(company);
    final plan = _cashPurchasePlan(before, {
      'kind': 'purchase_cash',
      'from_account': payment,
      'from_currency': currency,
      'from_minor': purchase.total,
      'to_quote': purchase.exchange,
      'at': at.toIso8601String(),
      'purchase_lines': [
        for (final l in purchase.entry.lines)
          {
            'account': l.account,
            'debit': l.debit,
            'credit': l.credit,
            'memo': l.memo,
          },
      ],
    }, at);
    return PurchasePosting(
      entry: JournalEntry(
        id: purchase.entry.id,
        companyId: company,
        currency: purchase.entry.currency,
        memo: purchase.entry.memo,
        bookedAt: at,
        lines: [
          for (final l in (plan['lines'] as List).cast<Map>())
            JournalLine(
              account: '${l['account']}',
              debit: l['debit'] as int,
              credit: l['credit'] as int,
              memo: '${l['memo'] ?? ''}',
            ),
        ],
      ),
      subtotal: purchase.subtotal,
      tax: purchase.tax,
      total: purchase.total,
      totalBase: purchase.totalBase,
      exchange: purchase.exchange,
      lines: purchase.lines,
      adjustments: purchase.adjustments,
      cashEvidence: {'before': before, 'plan': plan},
    );
  }

  void _recordDirectPurchaseCash(
    Map<String, dynamic> invoice,
    Map<String, dynamic> evidence,
    String actor,
  ) {
    final before = Map<String, dynamic>.from(evidence['before'] as Map),
        plan = Map<String, dynamic>.from(evidence['plan'] as Map);
    final company = '${invoice['company_id']}',
        key = '${invoice['journal_id']}';
    if (_monetaryHash(cashPositions(company)) != _monetaryHash(before)) {
      throw StateError('purchase_cash_reviewed_basis_changed');
    }
    _write(ForeignCashPosition.eventType, key, {
      ...plan,
      'id': key,
      'journal_id': key,
      'sequence': _integer(before['sequence']) + 1,
      'before_hash': _monetaryHash(before),
      'plan_hash': _monetaryHash(plan),
      'created_by': actor,
      'reference': invoice['id'],
      'reason': 'دفع فاتورة شراء نقدي أجنبي مرتبطة بمصدر نقد مثبت',
      'immutable': true,
      'posting_contract': ForeignCashPosition.contract,
      'linked_purchase_id': invoice['id'],
    });
    final after = cashPositions(company);
    cashAvailable(
      after,
      '${invoice['payment_account']}',
      '${invoice['functional_currency']}',
      DateTime.parse('${plan['at']}'),
    );
  }

  void _verifyDirectCash(
    Map<String, dynamic> row,
    Map<String, List<BigInt>> expected,
  ) {
    final evidence = Map<String, dynamic>.from(row['cash_evidence'] as Map);
    final before = Map<String, dynamic>.from(evidence['before'] as Map),
        saved = Map<String, dynamic>.from(evidence['plan'] as Map),
        request = Map<String, dynamic>.from(
          (evidence['plan'] as Map)['request'] as Map,
        );
    final plan = _cashPurchasePlan(
      before,
      request,
      DateTime.parse('${saved['at']}'),
    );
    final event = store.get(
      ForeignCashPosition.eventType,
      '${row['journal_id']}',
    );
    if (row['cash'] != true ||
        row['invoice_id'] != null ||
        plan['spot_minor'] != row['total_base_minor'] ||
        request['from_minor'] != row['total_minor'] ||
        request['from_currency'] != row['currency'] ||
        request['from_account'] != row['payment_account'] ||
        _monetaryHash(plan) != _monetaryHash(saved) ||
        event == null ||
        event['linked_purchase_id'] != row['id'] ||
        event['plan_hash'] != _monetaryHash(plan)) {
      throw StateError('purchase_foreign_cash_basis_invalid');
    }
    final payment = '${row['payment_account']}';
    expected[payment]![1] +=
        BigInt.from(plan['released_carrying_minor'] as int) -
        BigInt.from(row['total_base_minor'] as int);
    for (final line in (plan['fx_lines'] as List).cast<Map>()) {
      final amounts = expected.putIfAbsent(
        '${line['account']}',
        () => [BigInt.zero, BigInt.zero],
      );
      amounts[0] += BigInt.from(line['debit'] as int);
      amounts[1] += BigInt.from(line['credit'] as int);
    }
  }
}

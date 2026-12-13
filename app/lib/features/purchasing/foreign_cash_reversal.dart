part of 'purchase_posting.dart';

extension ForeignCashReversal on PurchasePostingEngine {
  String _cashFiscalYear(String company, DateTime at) {
    final policy = store.get('company_accounting_policy', company);
    final anchor = DateTime.tryParse('${policy?['fiscal_starts_on']}');
    if (anchor == null || policy?['accounting_basis'] != 'accrual') {
      throw StateError('cash_fiscal_policy_required');
    }
    DateTime boundary(int year) => DateTime.utc(
      year,
      anchor.month,
      anchor.day > DateTime.utc(year, anchor.month + 1, 0).day
          ? DateTime.utc(year, anchor.month + 1, 0).day
          : anchor.day,
    );
    final start = boundary(at.year);
    return (at.isBefore(start) ? boundary(at.year - 1) : start)
        .toIso8601String()
        .substring(0, 10);
  }

  Map<String, dynamic> previewCashReversal(String company, DateTime at) {
    final state = cashPositions(company);
    final events = store
        .list(ForeignCashPosition.eventType)
        .where((e) => e['company_id'] == company)
        .toList();
    if (events.isEmpty) throw StateError('cash_reversal_requires_latest_event');
    final last = events.singleWhere((e) => e['sequence'] == state['sequence']);
    final request = <String, dynamic>{
      'kind': 'reversal',
      'reverses_id': last['id'],
      'at': at.toUtc().toIso8601String(),
    };
    final plan = _cashPlan(state, request);
    final after = _afterCash(state, plan, 'preview');
    for (final account
        in (plan['cash_legs'] as List)
            .cast<Map>()
            .map((l) => '${l['account']}')
            .toSet()) {
      // Reversal must not consume functional cash already spent elsewhere.
      var delta = BigInt.zero;
      for (final line in (plan['lines'] as List).cast<Map>()) {
        if (line['account'] == account) {
          delta +=
              BigInt.from(line['debit'] as int) -
              BigInt.from(line['credit'] as int);
        }
      }
      final residualNow = cashAvailable(
        state,
        account,
        '${state['functional_currency']}',
        at,
      );
      var oldReserved = BigInt.zero, newReserved = BigInt.zero;
      for (final row in (state['positions'] as Map).values.cast<Map>()) {
        if (row['account'] == account) {
          oldReserved += BigInt.from(row['carrying_minor'] as int);
        }
      }
      for (final row in (after['positions'] as Map).values.cast<Map>()) {
        if (row['account'] == account) {
          newReserved += BigInt.from(row['carrying_minor'] as int);
        }
      }
      _safe(BigInt.from(residualNow) + delta + oldReserved - newReserved);
    }
    return {...plan, 'financial_fingerprint': _monetaryHash(plan)};
  }

  Map<String, dynamic> _cashReversal(
    Map<String, dynamic> state,
    Map<String, dynamic> request,
    DateTime at,
  ) {
    final original = store.get(
      ForeignCashPosition.eventType,
      '${request['reverses_id']}',
    );
    if (original == null ||
        original['company_id'] != state['company_id'] ||
        original['sequence'] != state['sequence'] ||
        original['kind'] == 'reversal' ||
        original['immutable'] != true) {
      throw StateError('cash_reversal_requires_latest_event');
    }
    if (original['linked_purchase_id'] != null) {
      throw StateError('purchase_cash_requires_linked_reversal');
    }
    if (original['linked_supplier_event_id'] != null) {
      throw StateError('supplier_payment_requires_linked_reversal');
    }
    final oldRequest = Map<String, dynamic>.from(original['request'] as Map);
    if (_cashFiscalYear(
          '${state['company_id']}',
          DateTime.parse('${oldRequest['at']}'),
        ) !=
        _cashFiscalYear('${state['company_id']}', at)) {
      throw StateError('cash_prior_year_reversal_requires_review');
    }
    final legs = <Map<String, dynamic>>[
      for (final leg in (original['cash_legs'] as List).cast<Map>())
        {
          ...Map<String, dynamic>.from(leg),
          'quantity_delta': -(leg['quantity_delta'] as int),
          'carrying_delta': -(leg['carrying_delta'] as int),
          'unrealized_delta': -(leg['unrealized_delta'] as int? ?? 0),
        },
    ];
    final lines = <JournalLine>[
      for (final line in (original['lines'] as List).cast<Map>())
        JournalLine(
          account: '${line['account']}',
          debit: _integer(line['credit']),
          credit: _integer(line['debit']),
          memo: 'عكس موثق للسند ${original['id']}',
        ),
    ];
    final entry = JournalEntry(
      id: 'reversal-preview',
      companyId: '${state['company_id']}',
      currency: '${state['functional_currency']}',
      memo: 'عكس سند نقد',
      lines: lines,
      bookedAt: at,
    );
    _validateEntry(entry);
    return {
      'request': request,
      'company_id': state['company_id'],
      'functional_currency': state['functional_currency'],
      'kind': 'reversal',
      'at': at.toIso8601String(),
      'before_hash': _monetaryHash(state),
      'cash_legs': legs,
      'fx_gain_minor': -(original['fx_gain_minor'] as int),
      'fx_account_code': original['fx_account_code'],
      'reclassified_gain_minor':
          -(original['reclassified_gain_minor'] as int? ?? 0),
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
}

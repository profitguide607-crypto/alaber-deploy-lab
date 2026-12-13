part of 'purchase_posting.dart';

extension ForeignCashPosition on PurchasePostingEngine {
  static const eventType = 'foreign_cash_event';
  static const contract = 'cash_quantity_carrying_v1';

  Map<String, dynamic> cashPositions(String company) {
    final base = _base(company);
    var state = <String, dynamic>{
      'company_id': company,
      'functional_currency': base,
      'sequence': 0,
      'last_at': null,
      'positions': <String, dynamic>{},
      'basis_hash': company,
    };
    final events =
        store.list(eventType).where((e) => e['company_id'] == company).toList()
          ..sort(
            (a, b) =>
                _integer(a['sequence']).compareTo(_integer(b['sequence'])),
          );
    for (final event in events) {
      if (event['posting_contract'] != contract ||
          event['immutable'] != true ||
          event['sequence'] != _integer(state['sequence']) + 1 ||
          event['before_hash'] != _monetaryHash(state) ||
          '${event['created_by'] ?? ''}'.isEmpty ||
          '${event['reference'] ?? ''}'.trim().isEmpty ||
          '${event['reason'] ?? ''}'.trim().length < 10) {
        throw StateError('cash_position_history_requires_review');
      }
      final plan = _cashPlan(
        state,
        Map<String, dynamic>.from(event['request'] as Map),
      );
      if (plan['kind'] == 'settlement_foreign') {
        final linked = store.get(
          PurchaseMonetaryPosition.eventType,
          '${event['id']}',
        );
        if (linked == null ||
            linked['plan_hash'] != event['plan_hash'] ||
            linked['cash_before_state'] is! Map ||
            _monetaryHash(linked['cash_before_state']) !=
                _monetaryHash(state)) {
          throw StateError('supplier_cash_link_evidence_invalid');
        }
      }
      if (plan['kind'] == 'purchase_cash') {
        final invoice = store.get(
          PurchasePostingEngine.invoiceType,
          '$company:${event['linked_purchase_id']}',
        );
        if (invoice == null ||
            invoice['journal_id'] != event['id'] ||
            invoice['cash_evidence'] is! Map ||
            _monetaryHash((invoice['cash_evidence'] as Map)['plan']) !=
                event['plan_hash']) {
          throw StateError('purchase_cash_link_evidence_invalid');
        }
      }
      if (plan['kind'] == 'purchase_return') {
        final returned = store.get(
          PurchasePostingEngine.returnType,
          '$company:${event['linked_return_id']}',
        );
        final linked = store.get(
          PurchaseMonetaryPosition.eventType,
          '${event['id']}',
        );
        if (returned == null ||
            returned['journal_id'] != event['id'] ||
            returned['cash_evidence'] is! Map ||
            _monetaryHash((returned['cash_evidence'] as Map)['plan']) !=
                event['plan_hash'] ||
            (returned['cash'] != true &&
                (linked == null ||
                    linked['plan_hash'] != event['plan_hash'] ||
                    _monetaryHash(linked['cash_before_state']) !=
                        _monetaryHash(state)))) {
          throw StateError(
            'purchase_foreign_cash_return_requires_linked_refund',
          );
        }
      }
      final journal = store.get(StockBook.journalType, '${event['id']}');
      if (_monetaryHash(plan) != event['plan_hash'] ||
          journal == null ||
          _monetaryHash(journal) !=
              _monetaryHash(_cashJournal(plan, '${event['id']}'))) {
        throw StateError('cash_position_history_requires_review');
      }
      state = _afterCash(state, plan, '${event['id']}');
    }
    return state;
  }

  String _cashKey(String account, String currency) =>
      jsonEncode([account, currency]);

  Map<String, dynamic> _cashRow(
    Map<String, dynamic> state,
    String account,
    String currency,
  ) {
    final rows = Map<String, dynamic>.from(state['positions'] as Map);
    return rows[_cashKey(account, currency)] is Map
        ? Map<String, dynamic>.from(rows[_cashKey(account, currency)] as Map)
        : {
            'account': account,
            'currency': currency,
            'quantity_minor': 0,
            'carrying_minor': 0,
            'unrealized_minor': 0,
            'unrealized_year': null,
          };
  }

  int _cashRelease(
    Map<String, dynamic> state,
    String account,
    String currency,
    int amount,
  ) {
    if (amount <= 0) throw StateError('cash_amount_invalid');
    if (currency == state['functional_currency']) return amount;
    final row = _cashRow(state, account, currency);
    final quantity = _integer(row['quantity_minor']),
        carrying = _integer(row['carrying_minor']);
    if (amount > quantity || quantity == 0) {
      throw StateError('foreign_cash_insufficient');
    }
    return amount == quantity
        ? carrying
        : _safe(
            BigInt.from(carrying) *
                BigInt.from(amount) ~/
                BigInt.from(quantity),
          );
  }

  Map<String, dynamic> _afterCash(
    Map<String, dynamic> state,
    Map<String, dynamic> plan,
    String id,
  ) {
    final positions = Map<String, dynamic>.from(state['positions'] as Map);
    for (final leg in (plan['cash_legs'] as List).cast<Map>()) {
      if (leg['currency'] == state['functional_currency']) continue;
      final row = _cashRow(
        {...state, 'positions': positions},
        '${leg['account']}',
        '${leg['currency']}',
      );
      final quantity = _safe(
        BigInt.from(_integer(row['quantity_minor'])) +
            BigInt.from(leg['quantity_delta'] as int),
      );
      final carrying = _safe(
        BigInt.from(_integer(row['carrying_minor'])) +
            BigInt.from(leg['carrying_delta'] as int),
      );
      if (quantity == 0 && carrying != 0) {
        throw StateError('cash_position_history_requires_review');
      }
      final unrealized = _signed(
        BigInt.from(row['unrealized_minor'] as int? ?? 0) +
            BigInt.from(leg['unrealized_delta'] as int? ?? 0),
      );
      if (quantity == 0 && unrealized != 0) {
        throw StateError('cash_unrealized_reconciliation_required');
      }
      positions[_cashKey('${leg['account']}', '${leg['currency']}')] = {
        'account': leg['account'],
        'currency': leg['currency'],
        'quantity_minor': quantity,
        'carrying_minor': carrying,
        'unrealized_minor': unrealized,
        'unrealized_year': unrealized == 0
            ? null
            : (leg['unrealized_year'] ?? row['unrealized_year']),
      };
    }
    return {
      ...state,
      'positions': positions,
      'sequence': _integer(state['sequence']) + 1,
      'last_at': plan['at'],
      'basis_hash': _monetaryHash([state['basis_hash'], id, plan]),
    };
  }

  /// Functional cash is the journal balance LESS foreign carrying already
  /// attributed to the same analytic account. Never count it a second time.
  int cashAvailable(
    Map<String, dynamic> state,
    String account,
    String currency,
    DateTime at,
  ) {
    final company = '${state['company_id']}',
        base = '${state['functional_currency']}';
    _cashAccount(company, account, currency, base);
    if (currency != base) {
      return _integer(_cashRow(state, account, currency)['quantity_minor']);
    }
    var reserved = BigInt.zero;
    for (final row in (state['positions'] as Map).values.cast<Map>()) {
      if (row['account'] == account) {
        reserved += BigInt.from(_integer(row['carrying_minor']));
      }
    }
    return _safe(_accountBalance(company, account, base, asOf: at) - reserved);
  }

  void _cashAccount(String company, String code, String currency, String base) {
    _paymentAccount(company, code, base);
    _account(company, code, currency, type: 'asset');
    if (store
            .list('ledger_account')
            .where(
              (r) =>
                  (r['_company'] ?? r['company_id']) == company &&
                  r['code'] == code,
            )
            .length !=
        1) {
      throw StateError('cash_account_ambiguous');
    }
  }

  String _dedicatedFx(String company, String role, String base) {
    final code = _role(company, role, 'expense');
    final row = _account(company, code, base, type: 'expense');
    if (row['role'] != role ||
        LocalCostPolicy.purposes.keys.any(
          (key) => LocalCostPolicy(store, company).policy[key] == row['id'],
        )) {
      throw StateError('cost_and_fx_accounts_must_be_distinct');
    }
    return code;
  }
}

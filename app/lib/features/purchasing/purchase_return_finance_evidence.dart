part of 'purchase_posting.dart';

extension _ReturnFinanceEvidence on PurchasePostingEngine {
  Map<String, dynamic> _returnFinanceJournal(
    Map<String, dynamic> plan,
    String id,
  ) => {
    'id': id,
    'company_id': plan['company_id'],
    'currency': plan['functional_currency'],
    'memo': 'مردود مشتريات ${id.split(':').last} على ${plan['invoice_id']}',
    'booked_at': plan['at'],
    'total_debit': plan['total_debit'],
    'total_credit': plan['total_credit'],
    'lines': plan['lines'],
    'immutable': true,
    'posting_contract': PurchasePostingEngine.contract,
  };

  void _recordReturnFinance(
    Map<String, dynamic> row,
    Map<String, dynamic> evidence,
    String actor,
  ) {
    final before = Map<String, dynamic>.from(evidence['before'] as Map),
        plan = Map<String, dynamic>.from(evidence['plan'] as Map);
    final company = '${row['company_id']}', key = '${row['journal_id']}';
    if (_monetaryHash(cashPositions(company)) != _monetaryHash(before)) {
      throw StateError('purchase_cash_reviewed_basis_changed');
    }
    if (row['cash'] != true) {
      final state = Map<String, dynamic>.from(
        evidence['liability_before'] as Map,
      );
      if (state['company_id'] != company ||
          state['invoice_id'] != row['invoice_id']) {
        throw StateError('purchase_reviewed_basis_changed');
      }
      final ledger = {
        'id': key,
        'company_id': company,
        'supplier_id': row['supplier_id'],
        'invoice_id': row['invoice_id'],
        'return_id': row['id'],
        'journal_id': key,
        'account_code': row['payment_account'],
        'currency': row['currency'],
        'functional_currency': row['functional_currency'],
        'kind': 'purchase_return',
        'debit': plan['offset_foreign_minor'],
        'credit': 0,
        'base_debit': plan['released_carrying_minor'],
        'base_credit': 0,
        'at': plan['at'],
        'posting_contract': PurchasePostingEngine.contract,
      };
      _write(PurchasePostingEngine.supplierLedgerType, key, ledger);
      _write(PurchaseMonetaryPosition.eventType, key, {
        ...plan,
        'id': key,
        'journal_id': key,
        'sequence': _integer(state['sequence']) + 1,
        'before_hash': _monetaryHash(state),
        'plan_hash': _monetaryHash(plan),
        'cash_before_state': before,
        'return_basis': (plan['request'] as Map)['basis'],
        'exchange_snapshot': row['exchange_snapshot'],
        'payment_account': '',
        'supplier_ledger_hash': _monetaryHash(ledger),
        'created_by': actor,
        'reason': 'مردود مرتبط بآخر رصيد ذمة واسترداد فعلي موثق',
        'request_hash': row['request_hash'],
        'immutable': true,
        'posting_contract': PurchaseMonetaryPosition.monetaryContract,
      });
    }
    _write(ForeignCashPosition.eventType, key, {
      ...plan,
      'id': key,
      'journal_id': key,
      'sequence': _integer(before['sequence']) + 1,
      'before_hash': _monetaryHash(before),
      'plan_hash': _monetaryHash(plan),
      'linked_return_id': row['id'],
      'created_by': actor,
      'reference': row['id'],
      'reason': 'سجل نقد مرتبط بمردود مع تحرير الذمة أو استرداد مثبت',
      'immutable': true,
      'posting_contract': ForeignCashPosition.contract,
    });
  }

  void _verifyReturnFinance(
    Map<String, dynamic> row,
    Map<String, List<BigInt>> expected,
  ) {
    final evidence = Map<String, dynamic>.from(row['cash_evidence'] as Map),
        before = Map<String, dynamic>.from(
          (row['cash_evidence'] as Map)['before'] as Map,
        ),
        saved = Map<String, dynamic>.from(
          (row['cash_evidence'] as Map)['plan'] as Map,
        );
    final liability = evidence['liability_before'] is Map
        ? Map<String, dynamic>.from(evidence['liability_before'] as Map)
        : null;
    final basis = Map<String, dynamic>.from(
      (saved['request'] as Map)['basis'] as Map,
    );
    final original = store.get(
      PurchasePostingEngine.invoiceType,
      '${row['company_id']}:${row['invoice_id']}',
    );
    if (original == null ||
        (basis.containsKey('original_invoice_hash') &&
            _monetaryHash(original) != basis['original_invoice_hash']) ||
        original['payment_account'] != basis['control_account'] ||
        original['currency'] != row['currency']) {
      throw StateError('purchase_refund_original_evidence_invalid');
    }
    final plan = _returnFinancePlan(liability, before, basis);
    final event = store.get(
      ForeignCashPosition.eventType,
      '${row['journal_id']}',
    );
    if (row['invoice_id'] != plan['invoice_id'] ||
        row['company_id'] != plan['company_id'] ||
        row['currency'] != plan['currency'] ||
        row['total_minor'] != plan['foreign_minor'] ||
        row['total_base_minor'] != basis['original_base_minor'] ||
        row['payment_account'] != basis['control_account'] ||
        _monetaryHash(plan) != _monetaryHash(saved) ||
        event == null ||
        event['linked_return_id'] != row['id'] ||
        event['plan_hash'] != _monetaryHash(plan)) {
      throw StateError('purchase_return_financial_basis_invalid');
    }
    final control = '${row['payment_account']}';
    expected[control]![0] -= BigInt.from(row['total_base_minor'] as int);
    void add(String code, int debit, int credit) {
      final totals = expected.putIfAbsent(
        code,
        () => [BigInt.zero, BigInt.zero],
      );
      totals[0] += BigInt.from(debit);
      totals[1] += BigInt.from(credit);
    }

    add(control, plan['released_carrying_minor'] as int, 0);
    if ((plan['refund_base_minor'] as int) > 0) {
      add('${plan['refund_account']}', plan['refund_base_minor'] as int, 0);
    }
    final difference = plan['fx_difference_minor'] as int;
    if (difference != 0) {
      add(
        '${plan['fx_account_code']}',
        difference < 0 ? -difference : 0,
        difference > 0 ? difference : 0,
      );
    }
    if (basis['supplier_reclassification_v1'] is Map) {
      for (final line in _returnReclassificationLines(
        Map<String, dynamic>.from(basis['supplier_reclassification_v1'] as Map),
        '${row['company_id']}',
        '${row['functional_currency']}',
      )) {
        add(line.account, line.debit, line.credit);
      }
    }
    expected.removeWhere(
      (_, amounts) => amounts[0] == BigInt.zero && amounts[1] == BigInt.zero,
    );
  }
}

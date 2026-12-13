part of 'purchase_posting.dart';

extension _PurchaseMonetaryPlan on PurchasePostingEngine {
  Map<String, dynamic> _monetaryPlan(
    Map<String, dynamic> state,
    String kind,
    int amount,
    Map<String, dynamic> quote,
    String payment,
    DateTime at, {
    String? fxCode,
    Map<String, dynamic>? cashBefore,
    Map<String, dynamic>? returnBasis,
    Map<String, dynamic>? supplierReclassification,
  }) {
    if (kind == 'purchase_return') {
      if (cashBefore == null || returnBasis == null) {
        throw StateError(
          'purchase_return_after_monetary_operation_requires_review',
        );
      }
      return _returnFinancePlan(state, cashBefore, returnBasis);
    }
    if (kind == 'settlement_foreign') {
      if (cashBefore == null) {
        throw StateError('foreign_cash_evidence_required');
      }
      return _supplierForeignPlan(
        state,
        cashBefore,
        amount,
        quote,
        payment,
        at,
        supplierReclassification: supplierReclassification,
      );
    }
    final company = '${state['company_id']}',
        base = '${state['functional_currency']}';
    if (!['settlement', 'revaluation'].contains(kind) ||
        at.isAfter(DateTime.now().toUtc()) ||
        at.isBefore(DateTime.parse('${state['last_at']}')) ||
        quote['from_currency'] != state['currency'] ||
        quote['to_currency'] != base ||
        quote['from_minor_unit'] != _digits('${state['currency']}') ||
        quote['to_minor_unit'] != _digits(base) ||
        quote['as_of'] != at.toIso8601String() ||
        (state['currency'] != base &&
            '${quote['source_rate_id'] ?? ''}'.isEmpty)) {
      throw StateError('monetary_scope_or_date_invalid');
    }
    final foreign = _integer(state['foreign_minor']),
        carrying = _integer(state['carrying_base_minor']);
    if (foreign == 0 ||
        amount <= 0 ||
        amount > foreign ||
        (kind == 'revaluation' &&
            (amount != foreign || state['currency'] == base))) {
      throw StateError('monetary_amount_invalid');
    }
    final converted = _convert(amount, quote);
    final released = kind == 'settlement'
        ? (amount == foreign
              ? carrying
              : _safe(
                  BigInt.from(carrying) *
                      BigInt.from(amount) ~/
                      BigInt.from(foreign),
                ))
        : carrying;
    final difference = _signed(BigInt.from(converted) - BigInt.from(released));
    final role = kind == 'settlement'
        ? ChartRole.fxRealized
        : ChartRole.fxUnrealized;
    var fx = '';
    if (difference != 0) {
      fx = fxCode ?? _role(company, role, 'expense');
      final account = _account(company, fx, base, type: 'expense');
      if (account['role'] != role ||
          fx == state['account_code'] ||
          fx == payment) {
        throw StateError('dedicated_fx_account_required');
      }
      final cost = LocalCostPolicy(store, company).policy;
      if (LocalCostPolicy.purposes.keys.any(
        (key) => cost[key] == account['id'],
      )) {
        throw StateError('cost_and_fx_accounts_must_be_distinct');
      }
    } else if (kind == 'revaluation') {
      throw StateError('revaluation_has_no_difference');
    }
    if (kind == 'settlement') {
      _paymentAccount(company, payment, base);
      if (payment == state['account_code'] || converted <= 0) {
        throw StateError('monetary_payment_account_invalid');
      }
    } else if (payment.isNotEmpty) {
      throw StateError('monetary_payment_account_invalid');
    }
    final lines = <JournalLine>[
      if (kind == 'settlement' && released > 0)
        JournalLine(
          account: '${state['account_code']}',
          debit: released,
          memo: 'تخفيض دفترية ذمة المورد',
        ),
      if (kind == 'settlement')
        JournalLine(
          account: payment,
          credit: converted,
          memo: 'سداد فعلي بالعملة الوظيفية',
        ),
      if (kind == 'revaluation' && difference != 0)
        JournalLine(
          account: '${state['account_code']}',
          debit: difference < 0 ? -difference : 0,
          credit: difference > 0 ? difference : 0,
          memo: 'إعادة قياس الذمة المتبقية',
        ),
      if (difference != 0)
        JournalLine(
          account: fx,
          debit: difference > 0 ? difference : 0,
          credit: difference < 0 ? -difference : 0,
          memo: kind == 'settlement'
              ? 'فرق محقق عن القيمة الدفترية المحررة'
              : 'فرق غير محقق عن آخر دفترية',
        ),
    ];
    final entry = JournalEntry(
      id: 'preview',
      companyId: company,
      currency: base,
      memo: 'معالجة ذمة مورد',
      lines: lines,
      bookedAt: at,
    );
    _validateEntry(entry);
    final plan = <String, dynamic>{
      'kind': kind,
      'company_id': company,
      'invoice_id': state['invoice_id'],
      'supplier_id': state['supplier_id'],
      'currency': state['currency'],
      'functional_currency': base,
      'account_code': state['account_code'],
      'foreign_minor': amount,
      'released_carrying_minor': released,
      'converted_minor': converted,
      'fx_difference_minor': difference,
      'fx_account_code': fx,
      'payment_account': payment,
      'remaining_foreign_minor': kind == 'settlement'
          ? foreign - amount
          : foreign,
      'remaining_carrying_minor': kind == 'settlement'
          ? carrying - released
          : converted,
      'before_hash': _monetaryHash(state),
      'at': at.toIso8601String(),
      'exchange_snapshot': quote,
      'lines': [
        for (final l in lines)
          {
            'account': l.account,
            'debit': l.debit,
            'credit': l.credit,
            'memo': l.memo,
          },
      ],
      'total_debit': entry.totalDebit,
      'total_credit': entry.totalCredit,
    };
    return kind == 'settlement'
        ? _applySupplierSettlementFx(plan, state, supplierReclassification)
        : plan;
  }

  Map<String, dynamic> _monetaryJournal(Map<String, dynamic> plan, String id) =>
      plan['kind'] == 'purchase_return'
      ? _returnFinanceJournal(plan, id)
      : {
          'id': id,
          'company_id': plan['company_id'],
          'currency': plan['functional_currency'],
          'memo': plan['kind'] == 'settlement_foreign'
              ? 'سداد ذمة مورد من مركز النقد الأجنبي'
              : plan['kind'] == 'settlement'
              ? 'سداد ذمة مورد بالعملة الوظيفية'
              : 'إعادة تقييم ذمة مورد أجنبية',
          'booked_at': plan['at'],
          'total_debit': plan['total_debit'],
          'total_credit': plan['total_credit'],
          'lines': plan['lines'],
          'immutable': true,
          'posting_contract': PurchaseMonetaryPosition.monetaryContract,
        };
}

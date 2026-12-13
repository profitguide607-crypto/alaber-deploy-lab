part of 'purchase_posting.dart';

/// A supplier payment owns ONE journal shared by its liability and cash events.
/// Frozen snapshots are replayed; no second expense voucher or cash journal.
extension _SupplierForeignCash on PurchasePostingEngine {
  Map<String, dynamic> _supplierForeignPlan(
    Map<String, dynamic> liability,
    Map<String, dynamic> cash,
    int amount,
    Map<String, dynamic> quote,
    String payment,
    DateTime at, {
    Map<String, dynamic>? supplierReclassification,
  }) {
    final company = '${liability['company_id']}',
        base = '${liability['functional_currency']}',
        currency = '${liability['currency']}';
    final owing = _integer(liability['foreign_minor']),
        liabilityValue = _integer(liability['carrying_base_minor']);
    if (currency == base ||
        cash['company_id'] != company ||
        cash['functional_currency'] != base ||
        amount <= 0 ||
        amount > owing ||
        at.isAfter(DateTime.now().toUtc()) ||
        at.isBefore(DateTime.parse('${liability['last_at']}')) ||
        (cash['last_at'] != null &&
            at.isBefore(DateTime.parse('${cash['last_at']}')))) {
      throw StateError('foreign_supplier_payment_scope_invalid');
    }
    _cashQuoteEvidence(quote, currency, base, at);
    _cashAccount(company, payment, currency, base);
    if (cashAvailable(cash, payment, currency, at) < amount) {
      throw StateError('foreign_cash_insufficient');
    }
    final cashReleased = _cashRelease(cash, payment, currency, amount);
    final supplierReleased = amount == owing
        ? liabilityValue
        : _safe(
            BigInt.from(liabilityValue) *
                BigInt.from(amount) ~/
                BigInt.from(owing),
          );
    final spot = _convert(amount, quote);
    final supplierLoss = _signed(
      BigInt.from(spot) - BigInt.from(supplierReleased),
    );
    final cashGain = _signed(BigInt.from(spot) - BigInt.from(cashReleased));
    final source = _cashRow(cash, payment, currency);
    final unrealized = source['unrealized_minor'] as int? ?? 0;
    var reclassified = 0;
    if (unrealized != 0) {
      if (source['unrealized_year'] != _cashFiscalYear(company, at)) {
        throw StateError('cash_prior_year_unrealized_requires_rollforward');
      }
      reclassified = amount == source['quantity_minor']
          ? unrealized
          : _signed(
              BigInt.from(unrealized) *
                  BigInt.from(amount) ~/
                  BigInt.from(source['quantity_minor'] as int),
            );
    }
    final fx = (supplierLoss != 0 || cashGain != 0 || reclassified != 0)
        ? _dedicatedFx(company, ChartRole.fxRealized, base)
        : '';
    final lines = <JournalLine>[
      if (supplierReleased > 0)
        JournalLine(
          account: '${liability['account_code']}',
          debit: supplierReleased,
          memo: 'تحرير دفترية ذمة المورد مرة واحدة',
        ),
      if (cashReleased > 0)
        JournalLine(
          account: payment,
          credit: cashReleased,
          memo: 'تحرير دفترية النقد الأجنبي الفعلي مرة واحدة',
        ),
      if (supplierLoss != 0)
        JournalLine(
          account: fx,
          debit: supplierLoss > 0 ? supplierLoss : 0,
          credit: supplierLoss < 0 ? -supplierLoss : 0,
          memo: 'فرق محقق مستقل لذمة المورد',
        ),
      if (cashGain != 0)
        JournalLine(
          account: fx,
          debit: cashGain < 0 ? -cashGain : 0,
          credit: cashGain > 0 ? cashGain : 0,
          memo: 'فرق محقق مستقل للمركز النقدي',
        ),
      if (reclassified != 0) ...[
        JournalLine(
          account: _dedicatedFx(company, ChartRole.fxUnrealized, base),
          debit: reclassified > 0 ? reclassified : 0,
          credit: reclassified < 0 ? -reclassified : 0,
          memo: 'تحرير غير المحقق للنقد المسدد',
        ),
        JournalLine(
          account: fx,
          debit: reclassified < 0 ? -reclassified : 0,
          credit: reclassified > 0 ? reclassified : 0,
          memo: 'إعادة تصنيف غير المحقق للنقد المسدد',
        ),
      ],
    ];
    final entry = JournalEntry(
      id: 'preview',
      companyId: company,
      currency: base,
      memo: 'سداد مورد من مركز نقد أجنبي',
      lines: lines,
      bookedAt: at,
    );
    _validateEntry(entry);
    final request = <String, dynamic>{
      'kind': 'supplier_settlement',
      'supplier_before': liability,
      'supplier_settlement_reclassification_v1': ?supplierReclassification,
      'from_account': payment,
      'from_currency': currency,
      'from_minor': amount,
      'to_quote': quote,
      'at': at.toIso8601String(),
    };
    final plan = <String, dynamic>{
      'kind': 'settlement_foreign',
      'company_id': company,
      'invoice_id': liability['invoice_id'],
      'supplier_id': liability['supplier_id'],
      'currency': currency,
      'functional_currency': base,
      'account_code': liability['account_code'],
      'foreign_minor': amount,
      'released_carrying_minor': supplierReleased,
      'converted_minor': spot,
      'fx_difference_minor': supplierLoss,
      'fx_account_code': fx,
      'payment_account': payment,
      'payment_currency': currency,
      'cash_released_carrying_minor': cashReleased,
      'cash_fx_gain_minor': cashGain,
      'reclassified_gain_minor': reclassified,
      'remaining_foreign_minor': owing - amount,
      'remaining_carrying_minor': liabilityValue - supplierReleased,
      'before_hash': _monetaryHash(liability),
      'cash_before_hash': _monetaryHash(cash),
      'at': at.toIso8601String(),
      'exchange_snapshot': quote,
      'request': request,
      'cash_legs': [
        {
          'account': payment,
          'currency': currency,
          'quantity_delta': -amount,
          'carrying_delta': -cashReleased,
          'unrealized_delta': -reclassified,
          'unrealized_year': source['unrealized_year'],
        },
      ],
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
    return _applySupplierSettlementFx(
      plan,
      liability,
      supplierReclassification,
    );
  }

  void _writeSupplierCashEvent(
    Map<String, dynamic> plan,
    Map<String, dynamic> before,
    String key,
    String actor,
    String reason,
  ) {
    final event = <String, dynamic>{
      ...plan,
      'id': key,
      'journal_id': key,
      'sequence': _integer(before['sequence']) + 1,
      'before_hash': _monetaryHash(before),
      'plan_hash': _monetaryHash(plan),
      'created_by': actor,
      'reason': reason.trim(),
      'reference': '${plan['invoice_id']}:$key',
      'immutable': true,
      'posting_contract': ForeignCashPosition.contract,
      'linked_supplier_event_id': key,
    };
    _write(ForeignCashPosition.eventType, key, event);
  }
}

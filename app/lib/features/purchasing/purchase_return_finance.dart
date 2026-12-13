part of 'purchase_posting.dart';

/// Return after monetary activity is a new sequenced document, not a rewrite
/// of the invoice's pre-payment balance. Any excess is an actual cash refund.
extension _PurchaseReturnFinance on PurchasePostingEngine {
  Map<String, dynamic> _returnFinancePlan(
    Map<String, dynamic>? liability,
    Map<String, dynamic> cash,
    Map<String, dynamic> basis,
  ) {
    final company = '${basis['company_id']}',
        base = '${basis['functional_currency']}',
        currency = '${basis['currency']}';
    final at = DateTime.parse('${basis['at']}').toUtc();
    if (cash['company_id'] != company ||
        cash['functional_currency'] != base ||
        at.isAfter(DateTime.now().toUtc()) ||
        (cash['last_at'] != null &&
            at.isBefore(DateTime.parse('${cash['last_at']}')))) {
      throw StateError('purchase_refund_scope_or_date_invalid');
    }
    if (liability != null &&
        (liability['company_id'] != company ||
            liability['invoice_id'] != basis['invoice_id'] ||
            liability['currency'] != currency ||
            liability['functional_currency'] != base ||
            at.isBefore(DateTime.parse('${liability['last_at']}')))) {
      throw StateError('purchase_refund_scope_or_date_invalid');
    }
    final amount = _integer(basis['foreign_minor']),
        original = _integer(basis['original_base_minor']);
    final owing = liability == null ? 0 : _integer(liability['foreign_minor']);
    final carrying = liability == null
        ? 0
        : _integer(liability['carrying_base_minor']);
    final offset = amount < owing ? amount : owing;
    final released = offset == 0
        ? 0
        : offset == owing
        ? carrying
        : _safe(
            BigInt.from(carrying) * BigInt.from(offset) ~/ BigInt.from(owing),
          );
    final refund = amount - offset;
    var received = 0;
    final payment = '${basis['refund_account'] ?? ''}';
    if (refund > 0) {
      if ('${basis['refund_reference'] ?? ''}'.trim().length < 6) {
        throw StateError('purchase_actual_refund_reference_required');
      }
      _cashAccount(company, payment, currency, base);
      final quote = Map<String, dynamic>.from(basis['refund_quote'] as Map);
      _cashQuoteEvidence(quote, currency, base, at);
      received = _convert(refund, quote);
      if (received <= 0) throw StateError('purchase_refund_value_invalid');
    }
    final difference = _signed(
      BigInt.from(released) + BigInt.from(received) - BigInt.from(original),
    );
    final control = '${basis['control_account']}';
    final lines = <JournalLine>[];
    var originalDebitCount = 0;
    for (final raw in (basis['original_lines'] as List).cast<Map>()) {
      final code = '${raw['account']}',
          debit = _integer(raw['debit']),
          credit = _integer(raw['credit']);
      if (code == control && debit == original && credit == 0) {
        originalDebitCount++;
        if (released > 0) {
          lines.add(
            JournalLine(
              account: control,
              debit: released,
              memo: 'تحرير دفترية الذمة الحالية للمردود مرة واحدة',
            ),
          );
        }
        if (received > 0) {
          lines.add(
            JournalLine(
              account: payment,
              debit: received,
              memo: 'استرداد نقد فعلي مرتبط بالمردود والمستند الأصلي',
            ),
          );
        }
      } else {
        _account(company, code, base);
        lines.add(
          JournalLine(
            account: code,
            debit: debit,
            credit: credit,
            memo: '${raw['memo'] ?? ''}',
          ),
        );
      }
    }
    if (originalDebitCount != 1 || amount <= 0) {
      throw StateError('purchase_return_financial_basis_invalid');
    }
    final fx = difference == 0
        ? ''
        : _dedicatedFx(company, ChartRole.fxRealized, base);
    if (difference != 0) {
      lines.add(
        JournalLine(
          account: fx,
          debit: difference < 0 ? -difference : 0,
          credit: difference > 0 ? difference : 0,
          memo: 'فرق مستقل بين دفترية الذمة والاسترداد وأساس المردود الأصلي',
        ),
      );
    }
    if (basis['supplier_reclassification_v1'] is Map) {
      final evidence = basis['supplier_reclassification_v1'] as Map;
      if (liability == null ||
          evidence['source_position_hash'] != _monetaryHash(liability) ||
          evidence['offset_foreign_minor'] != offset ||
          evidence['foreign_before_minor'] != owing ||
          evidence['fiscal_year'] != _cashFiscalYear(company, at)) {
        throw StateError('supplier_return_reclassification_evidence_invalid');
      }
      lines.addAll(
        _returnReclassificationLines(
          Map<String, dynamic>.from(
            basis['supplier_reclassification_v1'] as Map,
          ),
          company,
          base,
        ),
      );
    }
    final entry = JournalEntry(
      id: 'preview',
      companyId: company,
      currency: base,
      memo: 'معالجة مردود مرتبطة بالأرصدة الحالية',
      lines: lines,
      bookedAt: at,
    );
    _validateEntry(entry);
    return {
      'kind': 'purchase_return',
      'company_id': company,
      'invoice_id': basis['invoice_id'],
      'functional_currency': base,
      'currency': currency,
      'at': basis['at'],
      'request': {
        'kind': 'purchase_return',
        'liability_before': liability,
        'basis': basis,
        'at': basis['at'],
      },
      'foreign_minor': amount,
      'offset_foreign_minor': offset,
      'released_carrying_minor': released,
      'refund_foreign_minor': refund,
      'refund_base_minor': received,
      'refund_account': payment,
      'fx_difference_minor': difference,
      'fx_account_code': fx,
      'remaining_foreign_minor': owing - offset,
      'remaining_carrying_minor': carrying - released,
      'cash_legs': [
        if (refund > 0 && currency != base)
          {
            'account': payment,
            'currency': currency,
            'quantity_delta': refund,
            'carrying_delta': received,
            'unrealized_delta': 0,
            'unrealized_year': null,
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
  }

  PurchasePosting _withReturnFinance(
    PurchasePosting legacy,
    Map<String, dynamic> invoice,
    DateTime at,
    String refundAccount,
    String refundReference,
    int? refundRateMicro,
  ) {
    final company = '${invoice['company_id']}',
        currency = '${invoice['currency']}';
    final liability = invoice['cash'] == true
        ? null
        : supplierPosition(company, '${invoice['id']}');
    final owing = liability == null ? 0 : _integer(liability['foreign_minor']);
    final refund = legacy.total > owing ? legacy.total - owing : 0;
    if (refund > 0 &&
        store.list(PurchasePostingEngine.returnType).any((r) {
          final e = r['cash_evidence'];
          if (r['company_id'] != company ||
              e is! Map ||
              e['return_finance'] != true) {
            return false;
          }
          final p = e['plan'] as Map, b = (p['request'] as Map)['basis'] as Map;
          return (p['refund_foreign_minor'] as int) > 0 &&
              '${b['refund_reference']}'.trim() == refundReference.trim();
        })) {
      throw StateError('purchase_actual_refund_reference_already_used');
    }
    final quote = refund > 0
        ? _quote(company, currency, refundRateMicro ?? 0, at)
        : <String, dynamic>{};
    final before = cashPositions(company);
    final plan = _returnFinancePlan(liability, before, {
      'company_id': company,
      'invoice_id': invoice['id'],
      'functional_currency': invoice['functional_currency'],
      'currency': currency,
      'foreign_minor': legacy.total,
      'original_base_minor': legacy.totalBase,
      'control_account': invoice['payment_account'],
      'original_invoice_hash': _monetaryHash(invoice),
      if (liability != null)
        'supplier_reclassification_v1': _returnReclassificationBasis(
          liability,
          legacy.total,
          at,
        ),
      'refund_account': refundAccount,
      'refund_reference': refundReference.trim(),
      'refund_quote': quote,
      'at': at.toIso8601String(),
      'original_lines': [
        for (final l in legacy.entry.lines)
          {
            'account': l.account,
            'debit': l.debit,
            'credit': l.credit,
            'memo': l.memo,
          },
      ],
    });
    return PurchasePosting(
      entry: JournalEntry(
        id: legacy.entry.id,
        companyId: company,
        currency: legacy.entry.currency,
        memo: legacy.entry.memo,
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
      subtotal: legacy.subtotal,
      tax: legacy.tax,
      total: legacy.total,
      totalBase: legacy.totalBase,
      exchange: legacy.exchange,
      lines: legacy.lines,
      adjustments: legacy.adjustments,
      cashEvidence: {
        'return_finance': true,
        'before': before,
        'liability_before': liability,
        'plan': plan,
      },
    );
  }
}

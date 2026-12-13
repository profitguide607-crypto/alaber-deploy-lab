part of 'purchase_posting.dart';

/// Versioned return basis: signed loss on a supplier liability, not cash gain.
/// Legacy journals and fingerprints remain byte-identical on replay.
extension _ReturnReclassification on PurchasePostingEngine {
  Map<String, dynamic> _returnReclassificationBasis(
    Map<String, dynamic> state,
    int returned,
    DateTime at,
  ) {
    final company = '${state['company_id']}';
    final history = _supplierFxHistory(state, at);
    final outstanding = BigInt.from(history['outstanding_loss_minor'] as int);
    final sources = List<String>.from(history['source_event_ids'] as List);
    final owing = _integer(state['foreign_minor']);
    final offset = returned < owing ? returned : owing;
    final released = offset == 0
        ? 0
        : offset == owing
        ? _signed(outstanding)
        : _signed(outstanding * BigInt.from(offset) ~/ BigInt.from(owing));
    return {
      'contract': 'supplier_return_reclassification_v1',
      'source_event_ids': sources,
      'source_position_hash': _monetaryHash(state),
      'foreign_before_minor': owing,
      'offset_foreign_minor': offset,
      'outstanding_loss_minor': _signed(outstanding),
      'released_loss_minor': released,
      'remaining_loss_minor': _signed(outstanding - BigInt.from(released)),
      'fiscal_year': _cashFiscalYear(company, at),
      'realized_account': released == 0
          ? ''
          : _dedicatedFx(
              company,
              ChartRole.fxRealized,
              '${state['functional_currency']}',
            ),
      'unrealized_account': released == 0
          ? ''
          : _dedicatedFx(
              company,
              ChartRole.fxUnrealized,
              '${state['functional_currency']}',
            ),
    };
  }

  List<JournalLine> _returnReclassificationLines(
    Map<String, dynamic> basis,
    String company,
    String base,
  ) {
    final amount = basis['released_loss_minor'];
    final total = basis['outstanding_loss_minor'];
    final owing = _integer(basis['foreign_before_minor']);
    final offset = _integer(basis['offset_foreign_minor']);
    if (basis['contract'] != 'supplier_return_reclassification_v1' ||
        amount is! int ||
        total is! int ||
        offset > owing ||
        basis['remaining_loss_minor'] != total - amount ||
        amount !=
            (offset == 0
                ? 0
                : offset == owing
                ? total
                : _signed(
                    BigInt.from(total) *
                        BigInt.from(offset) ~/
                        BigInt.from(owing),
                  ))) {
      throw StateError('supplier_return_reclassification_evidence_invalid');
    }
    if (amount == 0) return [];
    final realized = _dedicatedFx(company, ChartRole.fxRealized, base);
    final unrealized = _dedicatedFx(company, ChartRole.fxUnrealized, base);
    if (basis['realized_account'] != realized ||
        basis['unrealized_account'] != unrealized) {
      throw StateError('supplier_return_reclassification_evidence_invalid');
    }
    return [
      JournalLine(
        account: realized,
        debit: amount > 0 ? amount : 0,
        credit: amount < 0 ? -amount : 0,
        memo: 'إعادة تصنيف جزء فرق الذمة غير المحقق عند المردود',
      ),
      JournalLine(
        account: unrealized,
        debit: amount < 0 ? -amount : 0,
        credit: amount > 0 ? amount : 0,
        memo: 'تحرير غير المحقق للجزء المرتجع دون مضاعفة فرق الصرف',
      ),
    ];
  }
}

extension _SupplierSettlementFxLines on PurchasePostingEngine {
  Map<String, dynamic> _applySupplierSettlementFx(
    Map<String, dynamic> plan,
    Map<String, dynamic> state,
    Map<String, dynamic>? basis,
  ) {
    if (basis == null) return plan; // Immutable legacy replay.
    if (basis['source_position_hash'] != _monetaryHash(state) ||
        basis['foreign_before_minor'] != state['foreign_minor'] ||
        basis['offset_foreign_minor'] != plan['foreign_minor'] ||
        basis['fiscal_year'] !=
            _cashFiscalYear(
              '${state['company_id']}',
              DateTime.parse('${plan['at']}'),
            )) {
      throw StateError('supplier_return_reclassification_evidence_invalid');
    }
    final extra = _returnReclassificationLines(
      basis,
      '${state['company_id']}',
      '${state['functional_currency']}',
    );
    final lines = [
      ...(plan['lines'] as List).cast<Map>(),
      for (final l in extra)
        {
          'account': l.account,
          'debit': l.debit,
          'credit': l.credit,
          'memo': 'إعادة تصنيف فرق الذمة غير المحقق للجزء المسدد',
        },
    ];
    final entry = JournalEntry(
      id: 'preview',
      companyId: '${state['company_id']}',
      currency: '${state['functional_currency']}',
      memo: 'سداد ذمة مورد',
      bookedAt: DateTime.parse('${plan['at']}'),
      lines: [
        for (final l in lines)
          JournalLine(
            account: '${l['account']}',
            debit: _integer(l['debit']),
            credit: _integer(l['credit']),
            memo: '${l['memo']}',
          ),
      ],
    );
    _validateEntry(entry);
    return {
      ...plan,
      'supplier_settlement_reclassification_v1': basis,
      'lines': lines,
      'total_debit': entry.totalDebit,
      'total_credit': entry.totalCredit,
    };
  }
}

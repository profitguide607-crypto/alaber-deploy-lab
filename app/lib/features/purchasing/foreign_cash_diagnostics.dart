part of 'purchase_posting.dart';

/// Read-only validation evidence; rejected previews never create a journal,
/// cash event, opening balance or background business transaction.
class CashPreviewRejection extends StateError {
  CashPreviewRejection(super.code, this.evidence);
  final Map<String, dynamic> evidence;
}

extension CashFundsEvidence on PurchasePostingEngine {
  Map<String, dynamic> cashFundsEvidence(
    Map<String, dynamic> state,
    String account,
    String currency,
    DateTime at,
  ) {
    final company = '${state['company_id']}',
        base = '${state['functional_currency']}';
    _cashAccount(company, account, currency, base);
    var reserved = BigInt.zero;
    for (final row in (state['positions'] as Map).values.cast<Map>()) {
      if (row['account'] == account) {
        reserved += BigInt.from(_integer(row['carrying_minor']));
      }
    }
    final ledger = _accountBalance(company, account, base, asOf: at);
    final residual = _signed(ledger - reserved);
    final quantity = currency == base
        ? residual
        : _integer(_cashRow(state, account, currency)['quantity_minor']);
    final journalIds =
        store
            .list(StockBook.journalType)
            .where(
              (j) =>
                  j['company_id'] == company &&
                  _lines(j).any((l) => l['account'] == account),
            )
            .map((j) => '${j['id']}')
            .toList()
          ..sort();
    final eventIds =
        store
            .list(ForeignCashPosition.eventType)
            .where(
              (e) =>
                  e['company_id'] == company &&
                  (e['cash_legs'] as List).cast<Map>().any(
                    (l) => l['account'] == account,
                  ),
            )
            .map((e) => '${e['id']}')
            .toList()
          ..sort();
    return {
      'company_id': company,
      'account': account,
      'currency': currency,
      'functional_currency': base,
      'as_of': at.toUtc().toIso8601String(),
      'functional_ledger_minor': _signed(ledger),
      'attributed_foreign_carrying_minor': _safe(reserved),
      'unattributed_functional_minor': residual,
      'available_currency_minor': quantity,
      'journal_ids': journalIds,
      'cash_event_ids': eventIds,
      'evidence_valid': residual >= 0,
      'amount_units': 'minor_units_not_natural_currency',
    };
  }
}

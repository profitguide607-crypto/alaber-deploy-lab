part of 'local_sales_accounting.dart';

extension SalesAftercareRefunds on LocalSalesAccounting {
  Map<String, dynamic> refundCustomerCredit({
    required String company,
    required String orderId,
    required String operationId,
    required String destinationRole,
    required int amount,
    required String actor,
  }) {
    throw StateError('refund_reservation_and_evidence_required');
  }

  Map<String, dynamic> _aftercareAsset(
    String company,
    String role,
    String currency,
  ) {
    final rows = store
        .list('ledger_account')
        .where(
          (r) =>
              (r['_company'] ?? r['company_id']) == company &&
              r['role'] == role &&
              r['account_type'] == 'asset' &&
              (r['is_posting'] == 1 || r['is_posting'] == true) &&
              (r['is_active'] == 1 || r['is_active'] == true) &&
              '${r['currencies'] ?? r['supported_currencies'] ?? r['currency']}'
                  .split(RegExp(r'[^A-Z]+'))
                  .contains(currency),
        )
        .toList();
    if (rows.length != 1) throw StateError('payment_account_invalid');
    return rows.single;
  }
}

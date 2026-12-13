/// Read-only classification. An outstanding CASH invoice is not credit merely
/// because it is unpaid. A customer undertaking cannot turn cash into credit.
class CustomerReceiptPaymentState {
  const CustomerReceiptPaymentState({
    required this.balance,
    required this.creditApproved,
  });
  final int? balance;
  final bool creditApproved;
  bool get valid =>
      balance != null && balance! >= 0 && balance! <= 9007199254740991;
  bool get paid => valid && balance == 0;
  bool get requiresUndertaking => valid && balance! > 0 && creditApproved;
  bool get canConfirm => paid || requiresUndertaking;
  String? get mode => paid
      ? 'paid'
      : requiresUndertaking
      ? 'credit'
      : null;

  static bool approvedCredit(Map<String, dynamic>? customer) =>
      customer != null &&
      (customer['customer_type'] ?? customer['kind']) == 'credit' &&
      customer['credit_status'] == 'approved';

  factory CustomerReceiptPaymentState.fromSnapshot(
    Map<String, dynamic> source, {
    required bool creditApproved,
  }) {
    final total = source['total_minor'], paid = source['paid_minor'];
    final balance = source['balance_minor'];
    final returned = source['returned_minor'] ?? 0;
    int? result;
    if (total is int &&
        paid is int &&
        total >= 0 &&
        paid >= 0 &&
        total <= 9007199254740991 &&
        paid <= total &&
        returned is int &&
        returned >= 0 &&
        returned <= total &&
        paid <= total - returned) {
      if (balance is int &&
          balance >= 0 &&
          balance == total - returned - paid) {
        // Returns may change the amount still due. Never silently replace an
        // explicit invalid balance with total-paid.
        result = balance;
      } else if (balance == null) {
        result = total - returned - paid;
      }
    }
    return CustomerReceiptPaymentState(
      balance: result,
      creditApproved: creditApproved,
    );
  }
}

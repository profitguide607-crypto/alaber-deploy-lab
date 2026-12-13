class ManualSalesInvoiceContract {
  const ManualSalesInvoiceContract._();

  /// Returns true only when the API response represents a complete, posted
  /// manual invoice. A legacy cash response with status `issued` is accepted
  /// only when its authoritative receipt id is present.
  static bool isConfirmed(Object? value, {required String paymentMethod}) {
    if (value is! Map) return false;
    final id = value['id'];
    final invoiceNumber = value['invoiceNumber'];
    final currency = value['currency'];
    final journalEntryId = value['journalEntryId'];
    final returnedMethod = value['paymentMethod'];
    final status = value['status'];
    final totalMinor = value['totalMinor'];
    final receiptId = value['receiptId'];

    if (id is! String ||
        id.trim().isEmpty ||
        invoiceNumber is! String ||
        invoiceNumber.trim().isEmpty ||
        currency is! String ||
        currency.trim().isEmpty ||
        journalEntryId is! String ||
        journalEntryId.trim().isEmpty ||
        returnedMethod != paymentMethod ||
        value['sourceType'] != 'manual_admin' ||
        totalMinor is! num ||
        !totalMinor.isFinite ||
        totalMinor <= 0 ||
        totalMinor > 9007199254740991 ||
        totalMinor != totalMinor.toInt()) {
      return false;
    }

    if (paymentMethod == 'cash') {
      return (status == 'paid' || status == 'issued') &&
          receiptId is String &&
          receiptId.trim().isNotEmpty;
    }
    return paymentMethod == 'credit' && status == 'issued' && receiptId == null;
  }
}

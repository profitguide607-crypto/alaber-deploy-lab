/// Read-only validation at the UI/cache boundary for local and server reports.
/// Missing or fractional amounts are not converted to zero or truncated.
abstract final class CustomerStatementResponse {
  static void validate(Map<String, dynamic> response) {
    final customer = response['customer'], rows = response['rows'];
    if (customer is! Map ||
        customer['id'] is! String ||
        '${customer['id']}'.isEmpty ||
        rows is! List) {
      throw StateError('customer_statement_response_invalid');
    }
    BigInt amount(Object? value, {bool signed = false}) {
      if (value is! int ||
          value.abs() > 9007199254740991 ||
          (!signed && value < 0)) {
        throw StateError('customer_statement_amount_invalid');
      }
      return BigInt.from(value);
    }

    final opening = amount(response['openingBalanceMinor'], signed: true),
        closing = amount(response['closingBalanceMinor'], signed: true);
    final debit = amount(response['totalDebitMinor']),
        credit = amount(response['totalCreditMinor']);
    var rowsDebit = BigInt.zero, rowsCredit = BigInt.zero;
    for (final row in rows) {
      if (row is! Map ||
          row['entry_number'] is! String ||
          '${row['entry_number']}'.isEmpty ||
          DateTime.tryParse('${row['occurred_at']}') == null) {
        throw StateError('customer_statement_row_invalid');
      }
      rowsDebit += amount(row['debit_minor']);
      rowsCredit += amount(row['credit_minor']);
    }
    if (rowsDebit != debit ||
        rowsCredit != credit ||
        opening + debit - credit != closing) {
      throw StateError('customer_statement_response_unreconciled');
    }
  }
}

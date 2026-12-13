import 'customer_statement_response.dart';

/// Reporting-only FIFO over the complete customer control-account history.
/// Posting-date age is NOT contractual overdue age or an actual allocation.
abstract final class CustomerAgingEvidence {
  static const bucketKeys = [
    'age0to30Minor',
    'age31to60Minor',
    'age61to90Minor',
    'age91plusMinor',
  ];

  static Map<String, dynamic> read({
    required Map<String, dynamic> history,
    required String currency,
    required DateTime asOf,
  }) {
    CustomerStatementResponse.validate(history);
    if (history['openingBalanceMinor'] != 0 ||
        !RegExp(r'^[A-Z]{3}$').hasMatch(currency) ||
        (history['currency'] != null && history['currency'] != currency)) {
      throw StateError('aging_full_history_and_currency_required');
    }
    final day = DateTime.utc(asOf.year, asOf.month, asOf.day);
    final seen = <String>{};
    final charges = <({DateTime day, String id, BigInt amount})>[];
    var credits = BigInt.zero;
    for (final row in (history['rows'] as List).cast<Map>()) {
      final id = row['entry_number'] as String;
      final at = DateTime.parse('${row['occurred_at']}').toUtc();
      final postedDay = DateTime.utc(at.year, at.month, at.day);
      if (!seen.add(id) ||
          postedDay.isAfter(day) ||
          row['currency'] != currency) {
        throw StateError('aging_history_scope_invalid');
      }
      final net =
          BigInt.from(row['debit_minor'] as int) -
          BigInt.from(row['credit_minor'] as int);
      if (net > BigInt.zero) {
        charges.add((day: postedDay, id: id, amount: net));
      } else {
        credits -= net;
      }
    }
    charges.sort((a, b) {
      final date = a.day.compareTo(b.day);
      return date != 0 ? date : a.id.compareTo(b.id);
    });
    final buckets = {for (final key in bucketKeys) key: BigInt.zero};
    for (final charge in charges) {
      final applied = credits < charge.amount ? credits : charge.amount;
      credits -= applied;
      final residual = charge.amount - applied;
      final age = day.difference(charge.day).inDays;
      final key =
          bucketKeys[age <= 30
              ? 0
              : age <= 60
              ? 1
              : age <= 90
              ? 2
              : 3];
      buckets[key] = buckets[key]! + residual;
    }
    final receivable = buckets.values.fold(BigInt.zero, (a, b) => a + b);
    final closing = BigInt.from(history['closingBalanceMinor'] as int);
    if (receivable - credits != closing) {
      throw StateError('aging_control_balance_mismatch');
    }
    int safe(BigInt value) {
      if (value.abs() > BigInt.from(9007199254740991)) {
        throw StateError('aging_amount_overflow');
      }
      return value.toInt();
    }

    return {
      'customerId': (history['customer'] as Map)['id'],
      'currency': currency,
      'asOf': day.toIso8601String().substring(0, 10),
      'basis': 'journal_posting_date',
      'allocationPolicy': 'reporting_fifo_not_actual_settlement',
      'contractualOverdueCalculated': false,
      for (final entry in buckets.entries) entry.key: safe(entry.value),
      'receivableMinor': safe(receivable),
      'customerCreditMinor': safe(credits),
      'ledgerClosingMinor': safe(closing),
      'controlArithmeticReconciled': true,
      'businessAcceptance': false,
    };
  }
}

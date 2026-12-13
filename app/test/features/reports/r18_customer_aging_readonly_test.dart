import 'package:app/features/reports/customer_aging_evidence.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final asOf = DateTime.utc(2026, 11, 5);
  Map<String, dynamic> row(String id, int age, int debit, [int credit = 0]) => {
    'entry_number': id,
    'occurred_at': asOf.subtract(Duration(days: age)).toIso8601String(),
    'debit_minor': debit,
    'credit_minor': credit,
    'currency': 'YER',
  };
  Map<String, dynamic> history(List<Map<String, dynamic>> rows) {
    final debit = rows.fold(0, (v, r) => v + (r['debit_minor'] as int));
    final credit = rows.fold(0, (v, r) => v + (r['credit_minor'] as int));
    return {
      'customer': {'id': 'c'},
      'rows': rows,
      'currency': 'YER',
      'openingBalanceMinor': 0,
      'totalDebitMinor': debit,
      'totalCreditMinor': credit,
      'closingBalanceMinor': debit - credit,
    };
  }

  Map<String, dynamic> read(List<Map<String, dynamic>> rows) =>
      CustomerAgingEvidence.read(
        history: history(rows),
        currency: 'YER',
        asOf: asOf,
      );
  test('boundary buckets count every posted amount exactly once', () {
    final result = read([
      for (final age in [0, 30, 31, 60, 61, 90, 91]) row('$age', age, 100),
    ]);
    expect(result['age0to30Minor'], 200);
    expect(result['age31to60Minor'], 200);
    expect(result['age61to90Minor'], 200);
    expect(result['age91plusMinor'], 100);
    expect(result['receivableMinor'], 700);
    expect(result['ledgerClosingMinor'], 700);
  });
  test('report-only credit allocation consumes oldest charge first', () {
    final result = read([
      row('new', 0, 100),
      row('old', 91, 100),
      row('mid', 40, 100),
      row('receipt', 0, 0, 150),
    ]);
    expect(result['age91plusMinor'], 0);
    expect(result['age31to60Minor'], 50);
    expect(result['age0to30Minor'], 100);
    expect(result['receivableMinor'], 150);
    expect(result['allocationPolicy'], 'reporting_fifo_not_actual_settlement');
    expect(result['contractualOverdueCalculated'], false);
  });
  test('customer credit is separate and never negative receivable aging', () {
    final result = read([row('credit', 20, 0, 225)]);
    expect(result['receivableMinor'], 0);
    expect(result['customerCreditMinor'], 225);
    expect(result['ledgerClosingMinor'], -225);
    expect(result['businessAcceptance'], false);
  });
  test('internal equal debit credit is not a new aged debt', () {
    final result = read([row('internal', 100, 50, 50)]);
    expect(result['receivableMinor'], 0);
    expect(result['customerCreditMinor'], 0);
  });
  test('unknown opening age cannot be fabricated', () {
    final h = history([])..['openingBalanceMinor'] = 10;
    h['closingBalanceMinor'] = 10;
    expect(
      () => CustomerAgingEvidence.read(history: h, currency: 'YER', asOf: asOf),
      throwsStateError,
    );
  });
  test('future entries and duplicate evidence require review', () {
    expect(() => read([row('future', -1, 100)]), throwsStateError);
    final r = row('same', 0, 100);
    expect(() => read([r, r]), throwsStateError);
  });
  test('mixed currencies are not silently added', () {
    expect(
      () => read([
        {...row('USD', 1, 100), 'currency': 'USD'},
      ]),
      throwsStateError,
    );
  });
  test('unreconciled totals and fractional amounts are blocked', () {
    final h = history([row('one', 0, 100)])..['closingBalanceMinor'] = 99;
    expect(
      () => CustomerAgingEvidence.read(history: h, currency: 'YER', asOf: asOf),
      throwsStateError,
    );
    final fractional = history([row('fraction', 0, 0)]);
    ((fractional['rows'] as List).single as Map)['debit_minor'] = 1.5;
    expect(
      () => CustomerAgingEvidence.read(
        history: fractional,
        currency: 'YER',
        asOf: asOf,
      ),
      throwsStateError,
    );
  });
  test('no activity yields zero buckets without business acceptance', () {
    final result = read([]);
    expect(result['receivableMinor'], 0);
    expect(result['customerCreditMinor'], 0);
    expect(result['basis'], 'journal_posting_date');
  });
}

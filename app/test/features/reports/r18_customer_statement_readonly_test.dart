import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/reports/customer_statement_evidence.dart';

// Evidence arithmetic only. No source document, DB, API or journal is posted.
Map<String, dynamic> entry(String id, String at, int debit, int credit) => {
  'id': id,
  'company_id': 'c',
  'customer_id': 'p',
  'currency': 'YER',
  'booked_at': at,
  'immutable': true,
  'total_debit': debit + credit,
  'total_credit': debit + credit,
  'memo': 'evidence',
  'lines': [
    {'account': 'ar', 'debit': debit, 'credit': credit},
    {'account': 'offset', 'debit': credit, 'credit': debit},
  ],
};
Map<String, dynamic> read(List<Map<String, dynamic>> rows) =>
    CustomerStatementEvidence.read(
      entries: rows,
      company: 'c',
      customer: 'p',
      account: 'ar',
      from: DateTime.utc(2026, 11, 2),
      until: DateTime.utc(2026, 11, 4),
    );
void main() {
  test('opening plus movement equals closing without writes', () {
    final rows = [
      entry('a', '2026-11-01T12:00:00Z', 10, 0),
      entry('b', '2026-11-02T12:00:00Z', 0, 3),
    ];
    final before = jsonEncode(rows), result = read(rows);
    expect(result['openingBalanceMinor'], 10);
    expect(result['totalCreditMinor'], 3);
    expect(result['closingBalanceMinor'], 7);
    expect(result['control_reconciliation_accepted'], false);
    expect(result['aging_accepted'], false);
    expect(jsonEncode(rows), before);
  });
  test('excludes other customers companies and future period entries', () {
    final rows = [
      entry('a', '2026-11-01T12:00:00Z', 10, 0),
      {...entry('b', 'invalid', 1, 0), 'customer_id': 'other'},
      {...entry('c', 'invalid', 1, 0), 'company_id': 'other'},
      entry('d', '2026-11-04T00:00:00Z', 10, 0),
    ];
    expect(read(rows)['closingBalanceMinor'], 10);
  });
  test('empty evidence does not imply accepted reconciliation', () {
    final result = read([]);
    expect(result['closingBalanceMinor'], 0);
    expect(result['currency'], null);
    expect(result['control_reconciliation_accepted'], false);
  });
  final defects = <String, void Function(Map<String, dynamic>)>{
    'invalid date': (r) => r['booked_at'] = 'invalid',
    'mutable journal': (r) => r['immutable'] = false,
    'draft journal': (r) => r['status'] = 'draft',
    'malformed currency': (r) => r['currency'] = 'BASE',
    'unbalanced detail': (r) => r['lines'][1]['credit'] = 9,
    'wrong header': (r) => r['total_debit'] = 9,
    'negative detail': (r) => r['lines'][0]['debit'] = -1,
    'floating amount': (r) => r['lines'][0]['debit'] = 1.5,
    'unsafe amount': (r) => r['lines'][0]['debit'] = 9007199254740992,
    'missing line': (r) => r['lines'] = [],
  };
  for (final item in defects.entries) {
    test('reject ${item.key} without writes', () {
      final row = entry('a', '2026-11-02T00:00:00Z', 10, 0);
      item.value(row);
      final before = jsonEncode(row);
      expect(() => read([row]), throwsStateError);
      expect(jsonEncode(row), before);
    });
  }
  test('reject duplicate source identity', () {
    final row = entry('a', '2026-11-02T00:00:00Z', 10, 0);
    expect(() => read([row, row]), throwsStateError);
  });
  test('never sums two currencies', () {
    expect(
      () => read([
        entry('a', '2026-11-02T00:00:00Z', 10, 0),
        {...entry('b', '2026-11-02T00:00:00Z', 10, 0), 'currency': 'USD'},
      ]),
      throwsStateError,
    );
  });
}

import 'package:app/features/reports/customer_statement_response.dart';
import 'package:app/features/orders/customer_statement_repository.dart';
import 'package:flutter_test/flutter_test.dart';

// Response snapshots only: no DB or API and no accounting postings.
Map<String, dynamic> response() => {
  'customer': {'id': 'fixture-customer', 'display_name': 'isolated'},
  'openingBalanceMinor': 10,
  'totalDebitMinor': 4,
  'totalCreditMinor': 3,
  'closingBalanceMinor': 11,
  'rows': [
    {
      'entry_number': 'fixture-1',
      'occurred_at': '2026-11-02',
      'debit_minor': 4,
      'credit_minor': 0,
    },
    {
      'entry_number': 'fixture-2',
      'occurred_at': '2026-11-03',
      'debit_minor': 0,
      'credit_minor': 3,
    },
  ],
};
void main() {
  test(
    'verified response exposes reconciled values without mutating input',
    () {
      final input = response();
      final value = CustomerStatement.fromJson(input);
      expect(value.closingMinor, 11);
      expect(input['closingBalanceMinor'], 11);
    },
  );
  test('wrong closing or header totals fail closed', () {
    expect(
      () => CustomerStatementResponse.validate({
        ...response(),
        'closingBalanceMinor': 12,
      }),
      throwsStateError,
    );
    expect(
      () => CustomerStatementResponse.validate({
        ...response(),
        'totalDebitMinor': 5,
        'closingBalanceMinor': 12,
      }),
      throwsStateError,
    );
  });
  test(
    'missing amount is not zero',
    () => expect(
      () => CustomerStatementResponse.validate(
        response()..remove('totalDebitMinor'),
      ),
      throwsStateError,
    ),
  );
  test(
    'fractional values are not truncated',
    () => expect(
      () => CustomerStatementResponse.validate({
        ...response(),
        'totalDebitMinor': 4.9,
      }),
      throwsStateError,
    ),
  );
  test('negative opening is valid but negative row debit is not', () {
    CustomerStatementResponse.validate({
      ...response(),
      'openingBalanceMinor': -10,
      'closingBalanceMinor': -9,
    });
    final input = response();
    (input['rows'] as List)[0]['debit_minor'] = -4;
    expect(() => CustomerStatementResponse.validate(input), throwsStateError);
  });
  test('malformed row and unsafe integer fail closed', () {
    expect(
      () => CustomerStatementResponse.validate({
        ...response(),
        'rows': [{}],
      }),
      throwsStateError,
    );
    expect(
      () => CustomerStatementResponse.validate({
        ...response(),
        'openingBalanceMinor': 9007199254740992,
      }),
      throwsStateError,
    );
  });
}

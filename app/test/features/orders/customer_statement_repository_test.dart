import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/orders/customer_statement_repository.dart';

void main() {
  test('statement parser preserves minor-unit balances and ledger rows', () {
    final payload = <String, dynamic>{
      'customer': {
        'id': 'customer-1',
        'display_name': 'عميل اختبار',
        'customer_type': 'cash',
        'credit_status': 'cash',
      },
      'openingBalanceMinor': 1250,
      'totalDebitMinor': 900,
      'totalCreditMinor': 250,
      'closingBalanceMinor': 1900,
      'rows': [
        {
          'entry_number': 'JE-2026-0001',
          'occurred_at': '2026-01-15T10:00:00.000Z',
          'description': 'فاتورة بيع',
          'debit_minor': 900,
          'credit_minor': 0,
        },
      ],
    };
    final mismatch = throwsA(
      isA<StateError>().having(
        (error) => error.message,
        'message',
        'customer_statement_response_unreconciled',
      ),
    );
    expect(() => CustomerStatement.fromJson(payload), mismatch);
    payload['rows'] = [
      ...payload['rows'] as List,
      {
        'entry_number': 'JE-2026-0002',
        'occurred_at': '2026-01-15T11:00:00.000Z',
        'description': 'دفعة اختبار',
        'debit_minor': 0,
        'credit_minor': 250,
      },
    ];
    expect(
      () =>
          CustomerStatement.fromJson({...payload, 'closingBalanceMinor': 1901}),
      mismatch,
    );
    final statement = CustomerStatement.fromJson(payload);

    expect(statement.customer.name, 'عميل اختبار');
    expect(statement.openingMinor, 1250);
    expect(statement.debitMinor, 900);
    expect(statement.creditMinor, 250);
    expect(statement.closingMinor, 1900);
    expect(statement.rows, hasLength(2));
    expect(statement.rows.first.number, 'JE-2026-0001');
    expect(statement.rows.first.debitMinor, 900);
    expect(statement.rows.last.number, 'JE-2026-0002');
    expect(statement.rows.last.creditMinor, 250);
  });
}

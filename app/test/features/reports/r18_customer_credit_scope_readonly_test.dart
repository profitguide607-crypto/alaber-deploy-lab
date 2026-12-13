import 'package:app/features/reports/customer_statement_evidence.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // In-memory journal evidence only, never persisted or used to create business.
  Map<String, dynamic> journal(String id, String debit, String credit) => {
    'id': id,
    'company_id': 'c',
    'customer_id': 'customer',
    'currency': 'YER',
    'booked_at': '2026-11-04T00:00:00Z',
    'immutable': true,
    'total_debit': 225,
    'total_credit': 225,
    'lines': [
      {'account': debit, 'debit': 225, 'credit': 0},
      {'account': credit, 'debit': 0, 'credit': 225},
    ],
  };
  Map<String, dynamic> read(List<Map<String, dynamic>> entries) =>
      CustomerStatementEvidence.read(
        entries: entries,
        company: 'c',
        customer: 'customer',
        account: 'AR',
        additionalAccounts: {'ADV', 'CREDIT'},
        from: DateTime.utc(2026, 11, 1),
        until: DateTime.utc(2026, 11, 5),
      );
  final sold = [
    journal('collection', 'CASH', 'ADV'),
    journal('sale', 'AR', 'REVENUE'),
    journal('release', 'ADV', 'AR'),
  ];
  test('prepayment customer liability cannot vanish before receipt', () {
    expect(read([sold.first])['closingBalanceMinor'], -225);
  });
  test('recognized fully paid sale reconciles both customer control sides', () {
    expect(read(sold)['closingBalanceMinor'], 0);
  });
  test(
    'paid return creates customer credit rather than a false zero balance',
    () {
      final response = read([...sold, journal('return', 'RETURNS', 'CREDIT')]);
      expect(response['closingBalanceMinor'], -225);
      expect(response['totalDebitMinor'], 450);
      expect(response['totalCreditMinor'], 675);
      expect(response['customer_control_accounts'], ['ADV', 'AR', 'CREDIT']);
    },
  );
  test(
    'documented refund clears customer credit without counting cash twice',
    () {
      expect(
        read([
          ...sold,
          journal('return', 'RETURNS', 'CREDIT'),
          journal('refund', 'CREDIT', 'CASH'),
        ])['closingBalanceMinor'],
        0,
      );
    },
  );
}

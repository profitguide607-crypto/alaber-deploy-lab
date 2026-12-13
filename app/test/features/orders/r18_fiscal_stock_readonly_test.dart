import 'package:app/features/accounting/fiscal_stock_evidence.dart';
import 'package:flutter_test/flutter_test.dart';

// Pure map arithmetic only: no database, business document or posting.
void main() {
  Map<String, dynamic> move(String id, String kind, int quantity, int cost) => {
    'id': id,
    'company_id': 'c',
    'currency': 'YER',
    'at': '2025-06-01T00:00:00Z',
    'product_id': 'p',
    'warehouse_id': 'w',
    'kind': kind,
    'quantity': quantity,
    'unit_cost': cost,
    'signed_qty': kind == 'sale' ? -quantity : quantity,
  };
  void check(List<Map<String, dynamic>> rows, int ledger) =>
      FiscalStockEvidence.requireMatch(
        moves: rows,
        company: 'c',
        currency: 'YER',
        until: DateTime.utc(2026),
        ledgerBalance: ledger,
      );
  test('exact returned carrying value overrides rounded unit cost', () {
    check([
      move('in', 'receipt', 3, 10),
      move('out', 'sale', 2, 10),
      {...move('return', 'returnIn', 1, 9), 'total_cost_minor': 10},
    ], 20);
  });
  test('ledger mismatch is rejected without a corrective write', () {
    expect(() => check([move('in', 'receipt', 1, 10)], 11), throwsStateError);
  });
  test('duplicate movement evidence cannot be counted twice', () {
    final row = move('same', 'receipt', 1, 10);
    expect(() => check([row, row], 20), throwsStateError);
  });
  test('contradictory signed quantity is blocked', () {
    expect(
      () => check([
        {...move('in', 'receipt', 1, 10), 'signed_qty': -1},
      ], 10),
      throwsStateError,
    );
  });
  test('future and other-company movements do not change period totals', () {
    check([
      move('in', 'receipt', 1, 10),
      {...move('future', 'receipt', 1, 20), 'at': '2026-01-01T00:00:00Z'},
      {...move('other', 'receipt', 1, 20), 'company_id': 'other'},
    ], 10);
  });
  test('foreign currency requires evidence instead of an invented rate', () {
    expect(
      () => check([
        {...move('in', 'receipt', 1, 10), 'currency': 'USD'},
      ], 10),
      throwsStateError,
    );
  });
  test('negative product stock cannot be hidden by another product', () {
    expect(
      () => check([
        move('out', 'sale', 1, 10),
        {...move('in', 'receipt', 2, 10), 'product_id': 'other'},
      ], 10),
      throwsStateError,
    );
  });
  test('unreviewed adjustment and unsafe values remain blockers', () {
    expect(() => check([move('a', 'adjust', 1, 10)], 10), throwsStateError);
    expect(
      () => check([move('huge', 'receipt', 9007199254740991, 2)], 0),
      throwsStateError,
    );
  });
  test('malformed historical dates are not silently skipped', () {
    expect(
      () => check([
        {...move('in', 'receipt', 1, 10), 'at': 'invalid'},
      ], 0),
      throwsStateError,
    );
  });
}

/// Read-only historical stock reconciliation. Never creates balancing entries.
abstract final class FiscalStockEvidence {
  static void requireMatch({
    required Iterable<Map<String, dynamic>> moves,
    required String company,
    required String currency,
    required DateTime until,
    required int ledgerBalance,
  }) {
    final maximum = BigInt.from(9007199254740991);
    var carrying = BigInt.zero;
    final seen = <String>{};
    final quantities = <String, BigInt>{};
    for (final row in moves) {
      if (row['company_id'] != company) continue;
      final at = DateTime.tryParse('${row['at']}')?.toUtc();
      if (at == null) throw StateError('fiscal_stock_date_invalid');
      if (!at.isBefore(until)) continue;
      final id = row['id'];
      if (row['currency'] != currency ||
          id is! String ||
          id.isEmpty ||
          !seen.add(id)) {
        throw StateError('fiscal_stock_evidence_invalid');
      }
      final quantity = row['quantity'], unit = row['unit_cost'];
      final product = row['product_id'], warehouse = row['warehouse_id'];
      if (quantity is! int ||
          quantity <= 0 ||
          quantity > 9007199254740991 ||
          unit is! int ||
          unit < 0 ||
          unit > 9007199254740991 ||
          product is! String ||
          product.isEmpty ||
          warehouse is! String ||
          warehouse.isEmpty) {
        throw StateError('fiscal_stock_evidence_invalid');
      }
      final explicit = row['total_cost_minor'];
      if (explicit != null && (explicit is! int || explicit < 0)) {
        throw StateError('fiscal_stock_evidence_invalid');
      }
      final value = explicit == null
          ? BigInt.from(quantity) * BigInt.from(unit)
          : BigInt.from(explicit as int);
      final direction = switch (row['kind']) {
        'receipt' || 'returnIn' => 1,
        'issue' || 'sale' => -1,
        _ => throw StateError('fiscal_stock_adjustment_requires_review'),
      };
      if (row['signed_qty'] != direction * quantity || value > maximum) {
        throw StateError('fiscal_stock_evidence_invalid');
      }
      // Length-prefixed scope avoids collisions in arbitrary user identifiers.
      final key = '${product.length}:$product${warehouse.length}:$warehouse';
      quantities[key] =
          (quantities[key] ?? BigInt.zero) +
          BigInt.from(direction) * BigInt.from(quantity);
      carrying += value * BigInt.from(direction);
    }
    if (ledgerBalance.abs() > 9007199254740991 ||
        quantities.values.any((v) => v.isNegative || v > maximum) ||
        carrying.isNegative ||
        carrying > maximum ||
        carrying != BigInt.from(ledgerBalance)) {
      throw StateError('fiscal_stock_ledger_mismatch');
    }
  }
}

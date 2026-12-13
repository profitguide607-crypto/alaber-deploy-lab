part of 'catalog_stock.dart';

/// Exact stock value, not a rounded average stored on the product card.
/// This read-only calculation never repairs historical journals or movements.
class StockValuation {
  const StockValuation({required this.quantity, required this.valueMinor});
  final int quantity;
  final int valueMinor;

  int get displayUnitCost => quantity == 0 ? 0 : valueMinor ~/ quantity;

  int costFor(int requested) {
    if (requested <= 0 || requested > quantity) {
      throw StateError('insufficient_valued_stock');
    }
    if (requested == quantity) return valueMinor;
    final numerator = BigInt.from(valueMinor) * BigInt.from(requested);
    final denominator = BigInt.from(quantity);
    return ((numerator + denominator ~/ BigInt.two) ~/ denominator).toInt();
  }
}

extension StockBookValuation on StockBook {
  static final BigInt _maximum = BigInt.from(9007199254740991);

  int _amount(Object? raw) {
    if (raw is! int || raw < 0 || raw > 9007199254740991) {
      throw StateError('stock_value_evidence_invalid');
    }
    return raw;
  }

  BigInt _movementValue(Map<String, dynamic> row) {
    final qty = _amount(row['quantity']);
    final unit = _amount(row['unit_cost']);
    if (qty == 0) throw StateError('stock_quantity_evidence_invalid');
    final value = row['total_cost_minor'] == null
        ? BigInt.from(qty) * BigInt.from(unit)
        : BigInt.from(_amount(row['total_cost_minor']));
    if (value > _maximum) throw StateError('stock_value_overflow');
    return value;
  }

  int _direction(Map<String, dynamic> row) {
    return switch (row['kind']) {
      'receipt' || 'returnIn' => 1,
      'issue' || 'sale' => -1,
      _ => throw StateError('stock_movement_kind_requires_review'),
    };
  }

  /// Company-wide ledger check catches, among other discrepancies, the legacy
  /// purchase path posting inventory once on the invoice and once on receipt.
  /// No variance journal is fabricated to make inconsistent history balance.
  void _reconcileInventory(String company, String currency, String account) {
    final accounts = store
        .list('ledger_account')
        .where(
          (r) =>
              (r['_company'] ?? r['company_id']) == company &&
              r['code'] == account &&
              r['role'] == ChartRole.inventoryMain &&
              r['account_type'] == 'asset' &&
              (r['is_active'] == true || r['is_active'] == 1) &&
              (r['is_posting'] == true || r['is_posting'] == 1) &&
              '${r['currencies'] ?? r['supported_currencies'] ?? r['currency'] ?? ''}'
                  .split(RegExp(r'[^A-Z]+'))
                  .contains(currency),
        );
    if (accounts.length != 1) {
      throw StateError('stock_inventory_account_requires_configuration');
    }
    var stock = BigInt.zero, ledger = BigInt.zero;
    for (final row in store.list(StockBook.type)) {
      if (row['company_id'] != company || row['currency'] != currency) continue;
      stock += _movementValue(row) * BigInt.from(_direction(row));
    }
    for (final row in store.list(StockBook.journalType)) {
      if (row['company_id'] != company || row['currency'] != currency) continue;
      if (row['lines'] is! List || row['immutable'] != true) {
        throw StateError('stock_journal_evidence_invalid');
      }
      var debit = BigInt.zero, credit = BigInt.zero;
      for (final line in row['lines'] as List) {
        if (line is! Map) throw StateError('stock_journal_evidence_invalid');
        final dr = BigInt.from(_amount(line['debit']));
        final cr = BigInt.from(_amount(line['credit']));
        if (dr > BigInt.zero && cr > BigInt.zero) {
          throw StateError('stock_journal_evidence_invalid');
        }
        debit += dr;
        credit += cr;
        if (line['account'] == account) ledger += dr - cr;
      }
      if (debit != credit ||
          debit != BigInt.from(_amount(row['total_debit'])) ||
          credit != BigInt.from(_amount(row['total_credit']))) {
        throw StateError('stock_journal_evidence_invalid');
      }
    }
    if (stock != ledger || stock < BigInt.zero || stock > _maximum) {
      throw StateError('stock_ledger_reconciliation_required');
    }
  }

  /// Same strict reconciliation used by valuation, exposed for an atomic
  /// document with multiple stock rows and a single accounting journal.
  void reconcileInventory({
    required String companyId,
    required String currency,
    required String inventoryAccount,
  }) {
    _reconcileInventory(companyId, currency, inventoryAccount);
  }

  StockValuation valuation({
    required String companyId,
    required String warehouseId,
    required String productId,
    required String currency,
    required String inventoryAccount,
  }) {
    final product = store.get('product', productId);
    if (product == null ||
        product['company_id'] != companyId ||
        product['warehouse_id'] != warehouseId ||
        !RegExp(r'^[A-Z]{3}$').hasMatch(currency)) {
      throw StateError('stock_scope_invalid');
    }
    var quantity = BigInt.zero, value = BigInt.zero;
    var hasReceipt = false;
    for (final row in store.list(StockBook.type)) {
      if (row['company_id'] != companyId ||
          row['warehouse_id'] != warehouseId ||
          row['product_id'] != productId) {
        continue;
      }
      if (row['currency'] != currency) {
        throw StateError('stock_currency_conversion_required');
      }
      final direction = _direction(row);
      final qty = _amount(row['quantity']);
      if (row['signed_qty'] != direction * qty) {
        throw StateError('stock_quantity_evidence_invalid');
      }
      quantity += BigInt.from(qty) * BigInt.from(direction);
      value += _movementValue(row) * BigInt.from(direction);
      hasReceipt = hasReceipt || row['kind'] == 'receipt';
    }
    if (!hasReceipt) {
      // Product-card opening quantity is not proof of a posted carrying value.
      throw StateError('stock_opening_receipt_required');
    }
    if (quantity < BigInt.zero ||
        quantity > _maximum ||
        value < BigInt.zero ||
        value > _maximum ||
        (quantity == BigInt.zero && value != BigInt.zero)) {
      throw StateError('stock_value_reconciliation_required');
    }
    _reconcileInventory(companyId, currency, inventoryAccount);
    return StockValuation(
      quantity: quantity.toInt(),
      valueMinor: value.toInt(),
    );
  }
}

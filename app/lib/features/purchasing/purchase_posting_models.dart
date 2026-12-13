part of 'purchase_posting.dart';

class PurchaseAccounts {
  const PurchaseAccounts({
    required this.inventory,
    required this.inputTax,
    required this.supplierPayable,
    required this.cashOrBank,
  });
  final String inventory, inputTax, supplierPayable, cashOrBank;
}

/// Document minor units. Discount is a line amount, taxBp is basis points.
class PurchaseLineInput {
  const PurchaseLineInput({
    required this.productId,
    required this.quantity,
    required this.unitCost,
    this.discount = 0,
    this.taxBp = 0,
    this.warehouseId,
  });
  final String productId;
  final int quantity, unitCost, discount, taxBp;
  final String? warehouseId;

  static int _safe(BigInt value) {
    if (value < BigInt.zero || value > BigInt.from(9007199254740991)) {
      throw StateError('purchase_amount_out_of_range');
    }
    return value.toInt();
  }

  int get gross => _safe(BigInt.from(quantity) * BigInt.from(unitCost));
  int get net => _safe(BigInt.from(gross) - BigInt.from(discount));
  int get tax => _safe(
    (BigInt.from(net) * BigInt.from(taxBp) + BigInt.from(5000)) ~/
        BigInt.from(10000),
  );
  int get total => _safe(BigInt.from(net) + BigInt.from(tax));
  Map<String, dynamic> toJson() => {
    'product_id': productId,
    'quantity': quantity,
    'unit_cost': unitCost,
    'discount': discount,
    'tax_bp': taxBp,
    'net_minor': net,
    'tax_minor': tax,
    if (warehouseId != null) 'warehouse_id': warehouseId,
  };
}

/// Only entry is posted, in the actual functional currency. Document values
/// remain separately labelled and are never summed with functional amounts.
class PurchasePosting {
  const PurchasePosting({
    required this.entry,
    required this.subtotal,
    required this.tax,
    required this.total,
    required this.totalBase,
    required this.exchange,
    required this.lines,
    this.adjustments = const {},
    this.cashEvidence = const {},
  });
  final JournalEntry entry;

  /// Backwards read compatibility only; not a second entry to post or display.
  JournalEntry get baseEntry => entry;
  final int subtotal, tax, total, totalBase;
  final Map<String, dynamic> exchange;
  final List<Map<String, dynamic>> lines;
  final Map<String, dynamic> adjustments;
  final Map<String, dynamic> cashEvidence;

  Object? _stableCash(Object? value) {
    if (value is Map) {
      return {
        for (final e in value.entries)
          if (e.key != 'at' && e.key != 'as_of') e.key: _stableCash(e.value),
      };
    }
    if (value is List) return value.map(_stableCash).toList();
    return value;
  }

  String get financialFingerprint {
    final fx = Map<String, dynamic>.from(exchange)..remove('as_of');
    return sha256
        .convert(
          utf8.encode(
            jsonEncode({
              'currency': entry.currency,
              'subtotal': subtotal,
              'tax': tax,
              'total': total,
              'total_base': totalBase,
              'exchange': fx,
              'lines': lines,
              'adjustments': adjustments,
              if (cashEvidence.isNotEmpty)
                'cash_evidence': _stableCash(cashEvidence),
              'journal': [
                for (final line in entry.lines)
                  [line.account, line.debit, line.credit],
              ],
            }),
          ),
        )
        .toString();
  }
}

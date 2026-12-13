class StockMovementLineDraft {
  const StockMovementLineDraft({
    required this.variantId,
    required this.variantLabel,
    required this.quantity,
    required this.unitCostMinor,
  });
  final String variantId;
  final String variantLabel;
  final int quantity;
  final int unitCostMinor;

  Map<String, dynamic> toJson() => {
    'variantId': variantId,
    'quantity': quantity,
    'unitCostMinor': unitCostMinor,
  };
}

class StockMovementDraft {
  const StockMovementDraft({
    required this.variantId,
    required this.variantLabel,
    required this.reference,
    required this.quantity,
    required this.receipt,
    required this.receiptType,
    required this.direction,
    required this.receiptLines,
    this.unitCostMinor,
  });
  final String variantId;
  final String variantLabel;
  final String reference;
  final int quantity;
  final bool receipt;
  final String receiptType;
  final String direction;
  final int? unitCostMinor;
  final List<StockMovementLineDraft> receiptLines;

  Map<String, dynamic> toJson() => receipt
      ? {
          'type': receiptType,
          'reference': reference,
          'lines': receiptLines.map((line) => line.toJson()).toList(),
        }
      : {
          'direction': direction,
          'reference': reference,
          'quantity': quantity,
          if (unitCostMinor != null) 'unitCostMinor': unitCostMinor,
        };
}

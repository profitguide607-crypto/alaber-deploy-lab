import 'package:app/features/catalog/inventory_movement_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'receipt draft serializes multiple stock lines without dropping cost units',
    () {
      const draft = StockMovementDraft(
        variantId: 'variant-a',
        variantLabel: 'Item A',
        reference: 'Purchase 2026-10',
        quantity: 5,
        receipt: true,
        receiptType: 'purchase',
        direction: 'increase',
        unitCostMinor: null,
        receiptLines: [
          StockMovementLineDraft(
            variantId: 'variant-a',
            variantLabel: 'Item A',
            quantity: 3,
            unitCostMinor: 1250,
          ),
          StockMovementLineDraft(
            variantId: 'variant-b',
            variantLabel: 'Item B',
            quantity: 2,
            unitCostMinor: 3300,
          ),
        ],
      );

      expect(draft.toJson(), {
        'type': 'purchase',
        'reference': 'Purchase 2026-10',
        'lines': [
          {'variantId': 'variant-a', 'quantity': 3, 'unitCostMinor': 1250},
          {'variantId': 'variant-b', 'quantity': 2, 'unitCostMinor': 3300},
        ],
      });
    },
  );
}

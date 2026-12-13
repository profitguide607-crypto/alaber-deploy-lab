import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/purchasing/supplier_fx_history.dart';

// Read-only arithmetic over evidence-shaped maps. No posting engine, database,
// document generator, API or real transaction is invoked. Not UI acceptance.
Map<String, dynamic> revaluation(int sequence, int loss) => {
  'id': 'r$sequence',
  'sequence': sequence,
  'kind': 'revaluation',
  'fx_difference_minor': loss,
};
Map<String, dynamic> payment(
  int sequence,
  int amount,
  int remaining, {
  bool foreign = false,
  Map<String, dynamic>? basis,
}) => {
  'id': 's$sequence',
  'sequence': sequence,
  'kind': foreign ? 'settlement_foreign' : 'settlement',
  'foreign_minor': amount,
  'remaining_foreign_minor': remaining,
  'at': '2026-11-03T00:00:00Z',
  'supplier_settlement_reclassification_v1': ?basis,
};
void main() {
  test('empty history changes nothing', () {
    expect(SupplierFxHistory.review([])['outstanding_loss_minor'], 0);
  });
  for (final foreign in [false, true]) {
    test('legacy partial payment allocates signed loss; foreign=$foreign', () {
      final rows = [revaluation(1, 9), payment(2, 1, 2, foreign: foreign)];
      final before = jsonEncode(rows), result = SupplierFxHistory.review(rows);
      expect(result['outstanding_loss_minor'], 6);
      expect(
        (result['legacy_releases'] as List).single['released_loss_minor'],
        3,
      );
      expect(jsonEncode(rows), before);
    });
    test('full payment releases exact residual; foreign=$foreign', () {
      final rows = [
        revaluation(1, 10),
        payment(2, 1, 2, foreign: foreign),
        payment(3, 2, 0, foreign: foreign),
      ];
      final result = SupplierFxHistory.review(rows);
      expect(result['outstanding_loss_minor'], 0);
      expect(
        (result['legacy_releases'] as List)
            .map((e) => e['released_loss_minor'])
            .toList(),
        [3, 7],
      );
    });
  }
  test('negative gain allocation never changes sign through rounding', () {
    final result = SupplierFxHistory.review([
      revaluation(1, -10),
      payment(2, 1, 2),
      payment(3, 2, 0),
    ]);
    expect(result['outstanding_loss_minor'], 0);
    expect(
      (result['legacy_releases'] as List)
          .map((e) => e['released_loss_minor'])
          .toList(),
      [-3, -7],
    );
  });
  test('already versioned payment never requests another correction', () {
    final result = SupplierFxHistory.review([
      revaluation(1, 9),
      payment(
        2,
        1,
        2,
        basis: {'outstanding_loss_minor': 9, 'released_loss_minor': 3},
      ),
    ]);
    expect(result['outstanding_loss_minor'], 6);
    expect(result['legacy_releases'], isEmpty);
  });
  test('zero rounded allocation emits no synthetic correction', () {
    final result = SupplierFxHistory.review([
      revaluation(1, 1),
      payment(2, 1, 99),
    ]);
    expect(result['outstanding_loss_minor'], 1);
    expect(result['legacy_releases'], isEmpty);
  });
  test('return releases the already allocated residual only', () {
    final result = SupplierFxHistory.review([
      revaluation(1, 9),
      payment(2, 1, 2),
      {
        'id': 'return',
        'sequence': 3,
        'kind': 'purchase_return',
        'return_basis': {
          'supplier_reclassification_v1': {
            'outstanding_loss_minor': 6,
            'released_loss_minor': 3,
          },
        },
      },
    ]);
    expect(result['outstanding_loss_minor'], 3);
  });
  final invalid = <String, List<Map<String, dynamic>>>{
    'duplicate sequence': [revaluation(1, 9), payment(1, 1, 2)],
    'duplicate id': [
      revaluation(1, 9),
      {...payment(2, 1, 2), 'id': 'r1'},
    ],
    'unknown event': [
      {'id': 'x', 'sequence': 1, 'kind': 'unknown'},
    ],
    'unsafe amount': [revaluation(1, 9007199254740992)],
    'negative payment': [revaluation(1, 9), payment(2, -1, 3)],
    'negative residual': [revaluation(1, 9), payment(2, 1, -1)],
    'mismatched release basis': [
      revaluation(1, 9),
      payment(
        2,
        1,
        2,
        basis: {'outstanding_loss_minor': 9, 'released_loss_minor': 4},
      ),
    ],
    'legacy return with orphan FX': [
      revaluation(1, 9),
      {'id': 't', 'sequence': 2, 'kind': 'purchase_return'},
    ],
  };
  for (final item in invalid.entries) {
    test('reject ${item.key} without writes', () {
      final before = jsonEncode(item.value);
      expect(() => SupplierFxHistory.review(item.value), throwsStateError);
      expect(jsonEncode(item.value), before);
    });
  }
}

import 'package:app/features/accounting/sales_return_inspection.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final lines = [
    {'product_id': 'p', 'quantity': 2},
  ];
  Map<String, dynamic> row(String condition) => {
    'lines': lines,
    'inspection': {
      'conditions': {'p': condition},
      'actor_id': 'warehouse-user',
      'inspected_at': '2026-01-01T10:00:00Z',
      'note': 'Physical inspection completed',
    },
  };
  test('explicit saleable inspection passes pure contract only', () {
    SalesReturnInspection.requireSaleable(row('saleable'));
  });
  test('uninspected historical pending return is not assumed saleable', () {
    expect(
      () => SalesReturnInspection.requireSaleable({'lines': lines}),
      throwsStateError,
    );
  });
  test('damaged and held goods cannot become saleable stock', () {
    for (final condition in ['damaged', 'inspection_hold']) {
      final value = SalesReturnInspection.validate(
        lines: lines,
        classifications: {'p': condition},
        note: 'Needs approved disposition',
      );
      expect(value['p'], condition);
      expect(
        () => SalesReturnInspection.requireSaleable(row(condition)),
        throwsStateError,
      );
    }
  });
  test('all lines must be classified with no unknown products', () {
    expect(
      () => SalesReturnInspection.validate(
        lines: lines,
        classifications: {},
        note: 'Valid note',
      ),
      throwsStateError,
    );
    expect(
      () => SalesReturnInspection.validate(
        lines: lines,
        classifications: {'p': 'saleable', 'x': 'saleable'},
        note: 'Valid note',
      ),
      throwsStateError,
    );
  });
  test('unknown condition cannot silently map to saleable', () {
    expect(
      () => SalesReturnInspection.validate(
        lines: lines,
        classifications: {'p': 'unknown'},
        note: 'Valid note',
      ),
      throwsStateError,
    );
  });
  test('duplicate lines and unsafe quantities are rejected', () {
    expect(
      () => SalesReturnInspection.validate(
        lines: [...lines, ...lines],
        classifications: {'p': 'saleable'},
        note: 'Valid note',
      ),
      throwsStateError,
    );
    expect(
      () => SalesReturnInspection.validate(
        lines: [
          {'product_id': 'p', 'quantity': 0},
        ],
        classifications: {'p': 'saleable'},
        note: 'Valid note',
      ),
      throwsStateError,
    );
  });
  test('inspection requires real note and attributable actor/date', () {
    expect(
      () => SalesReturnInspection.validate(
        lines: lines,
        classifications: {'p': 'saleable'},
        note: '  ',
      ),
      throwsStateError,
    );
    final invalid = row('saleable');
    (invalid['inspection'] as Map)['actor_id'] = '';
    expect(
      () => SalesReturnInspection.requireSaleable(invalid),
      throwsStateError,
    );
  });
  test('classification does not mutate input or create movement fields', () {
    final classifications = {'p': 'saleable'};
    final result = SalesReturnInspection.validate(
      lines: lines,
      classifications: classifications,
      note: 'Valid note',
    );
    result['p'] = 'damaged';
    expect(classifications['p'], 'saleable');
    expect(lines.single.keys, unorderedEquals(['product_id', 'quantity']));
  });
}

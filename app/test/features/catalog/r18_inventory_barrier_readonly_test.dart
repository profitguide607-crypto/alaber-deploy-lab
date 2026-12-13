import 'dart:convert';

import 'package:app/features/catalog/inventory_attempt_barrier.dart';
import 'package:flutter_test/flutter_test.dart';

// Inert metadata maps only. No SQLite, stock repository, outbox worker or send.
void main() {
  Map<String, dynamic> reservation() => InventoryAttemptBarrier.reservation(
    company: 'A',
    warehouse: 'W',
    actor: 'viewer',
    key: 'display-attempt-key-0001',
    currency: 'YER',
    base: 'https://example.invalid',
    receipt: true,
    variant: null,
    data: {'reference': 'display-only', 'lines': <Object>[]},
  );
  bool blocked({
    List<Map<String, dynamic>> attempts = const [],
    List<Map<String, dynamic>> movements = const [],
    List<Map<String, dynamic>> operations = const [],
  }) => InventoryAttemptBarrier.needsReview(
    company: 'A',
    warehouse: 'W',
    attempts: attempts,
    movements: movements,
    operations: operations,
  );

  test(
    'empty metadata does not claim anything posted',
    () => expect(blocked(), false),
  );
  test('JSON-surviving reservation blocks a reconstructed panel', () {
    final restored =
        jsonDecode(jsonEncode(reservation())) as Map<String, dynamic>;
    expect(blocked(attempts: [restored]), true);
    expect(restored['key'], 'display-attempt-key-0001');
  });
  test('reservation freezes caller edits', () {
    final data = <String, dynamic>{
      'nested': [1],
    };
    final row = InventoryAttemptBarrier.reservation(
      company: 'A',
      warehouse: 'W',
      actor: 'viewer',
      key: 'display-attempt-key-0001',
      currency: 'YER',
      base: 'https://example.invalid',
      receipt: true,
      variant: null,
      data: data,
    );
    (data['nested'] as List).add(2);
    expect(row['data'], {
      'nested': [1],
    });
  });
  for (final state in [
    'review_required',
    'pending',
    'sending',
    'failed',
    'conflict',
    'dead_letter',
    'unposted_local',
    '',
    'unknown',
  ]) {
    test('retains original key for state $state', () {
      final row = {...reservation(), 'status': state};
      expect(blocked(attempts: [row]), true);
      expect(row['key'], 'display-attempt-key-0001');
    });
  }
  test(
    'verified response metadata remains stored but not a bank or stock proof',
    () {
      expect(
        blocked(
          attempts: [
            {
              ...reservation(),
              'status': 'response_verified',
              'receipt_id': 'display-response-id',
            },
          ],
        ),
        false,
      );
    },
  );
  for (final entry in {
    'protocol': 'unknown',
    'key': 'short',
    'receipt_id': '',
  }.entries) {
    test('corrupt verified marker ${entry.key} remains fenced', () {
      expect(
        blocked(
          attempts: [
            {
              ...reservation(),
              'status': 'response_verified',
              'receipt_id': 'display-response-id',
              entry.key: entry.value,
            },
          ],
        ),
        true,
      );
    });
  }
  for (final owner in [null, '', 3]) {
    test('ambiguous company $owner blocks safely', () {
      expect(
        blocked(
          attempts: [
            {...reservation(), 'company_id': owner},
          ],
        ),
        true,
      );
    });
  }
  test(
    'conflicting company aliases cannot conceal attempt',
    () => expect(
      blocked(
        attempts: [
          {...reservation(), 'companyId': 'B'},
        ],
      ),
      true,
    ),
  );
  test(
    'other verified company does not expose or block this company',
    () => expect(
      blocked(
        attempts: [
          {...reservation(), 'company_id': 'B'},
        ],
      ),
      false,
    ),
  );
  test(
    'other warehouse remains isolated',
    () => expect(
      blocked(
        attempts: [
          {...reservation(), 'warehouse_id': 'other'},
        ],
      ),
      false,
    ),
  );
  for (final place in [null, '', 9]) {
    test(
      'missing warehouse $place cannot authorize a fresh key',
      () => expect(
        blocked(
          attempts: [
            {...reservation(), 'warehouse_id': place},
          ],
        ),
        true,
      ),
    );
  }
  for (final flag in ['unposted_local', 'local_pending']) {
    for (final value in [true, 1]) {
      test('legacy movement $flag=$value remains unchanged', () {
        final row = {'company_id': 'A', 'warehouse_id': 'W', flag: value};
        expect(blocked(movements: [row]), true);
        expect(row[flag], value);
      });
    }
  }
  test(
    'posted false legacy draft is not official balance',
    () => expect(
      blocked(
        movements: [
          {'company_id': 'A', 'warehouse_id': 'W', 'posted': false},
        ],
      ),
      true,
    ),
  );
  for (final state in [
    'pending',
    'sending',
    'failed',
    'conflict',
    'dead_letter',
  ]) {
    test(
      'inspect all unresolved outbox states $state without claiming or replay',
      () {
        final operation = {
          'status': state,
          'operation_id': 'original-key',
          'payload_json': jsonEncode({'companyId': 'A', 'warehouseId': 'W'}),
        };
        expect(blocked(operations: [operation]), true);
        expect(operation['operation_id'], 'original-key');
      },
    );
  }
  for (final raw in ['bad-json', '[]', 'null', '{}']) {
    test(
      'malformed outbox $raw cannot enable duplicate',
      () => expect(
        blocked(
          operations: [
            {'payload_json': raw},
          ],
        ),
        true,
      ),
    );
  }
  test(
    'foreign scoped operation remains private',
    () => expect(
      blocked(
        operations: [
          {'payload_json': '{"companyId":"B","warehouseId":"W"}'},
        ],
      ),
      false,
    ),
  );
  test(
    'outbox blocks even with verified local response marker',
    () => expect(
      blocked(
        attempts: [
          {
            ...reservation(),
            'status': 'response_verified',
            'receipt_id': 'display-id',
          },
        ],
        operations: [
          {'payload_json': '{"companyId":"A","warehouseId":"W"}'},
        ],
      ),
      true,
    ),
  );
  test('exact readback is required', () {
    final row = reservation();
    InventoryAttemptBarrier.verifyReadback(row, jsonDecode(jsonEncode(row)));
    expect(
      () => InventoryAttemptBarrier.verifyReadback(row, {
        ...row,
        'key': 'replacement',
      }),
      throwsStateError,
    );
    expect(
      () => InventoryAttemptBarrier.verifyReadback(row, null),
      throwsStateError,
    );
  });
  test(
    'record ids cannot collide at separator boundary',
    () => expect(
      InventoryAttemptBarrier.recordId('A:B', 'C'),
      isNot(InventoryAttemptBarrier.recordId('A', 'B:C')),
    ),
  );
  for (final field in ['company_id', 'warehouse_id']) {
    test(
      'verified marker with missing $field cannot unlock warehouse',
      () => expect(
        blocked(
          attempts: [
            {
              ...reservation(),
              'status': 'response_verified',
              'receipt_id': 'display-id',
              field: null,
            },
          ],
        ),
        true,
      ),
    );
  }
}

import 'dart:convert';

import 'package:app/features/catalog/inventory_review_snapshot.dart';
import 'package:app/features/catalog/inventory_attempt_barrier.dart';
import 'package:flutter_test/flutter_test.dart';

// Inert display values. No financial repository, SQLite, API or actual outbox.
void main() {
  const key = 'display-original-key-001';
  Map<String, dynamic> attempt() => {
    'company_id': 'A',
    'warehouse_id': 'W',
    'actor_id': 'viewer',
    'key': key,
    'protocol': InventoryAttemptBarrier.protocol,
    'status': 'review_required',
    'data': {'secret': 'must-never-render'},
    'base': 'https://secret.invalid/?token=hidden',
  };
  Map<String, dynamic> operation([Map<String, dynamic>? body]) => {
    'operation_id': key,
    'entity_type': 'inventory_receipt',
    'status': 'pending',
    'payload_json': jsonEncode(
      body ?? {'companyId': 'A', 'warehouseId': 'W', 'idempotencyKey': key},
    ),
  };
  InventoryReviewSnapshot view({
    List<Map<String, dynamic>>? attempts,
    List<Map<String, dynamic>> movements = const [],
    List<Map<String, dynamic>> operations = const [],
  }) => InventoryReviewSnapshot.project(
    actor: 'viewer',
    company: 'A',
    warehouse: 'W',
    attempts: attempts ?? [attempt()],
    movements: movements,
    operations: operations,
  );
  test('own original key is immutable and exposes no raw payload or URL', () {
    final row = attempt();
    final result = view(attempts: [row]);
    expect(result.entries.single.key, key);
    expect(result.blocked, true);
    row['key'] = 'changed';
    expect(result.entries.single.key, key);
    expect(() => result.entries.clear(), throwsUnsupportedError);
    expect(result.entries.single.state, InventoryReviewState.held);
  });
  for (final entry in {
    'company_id': 'B',
    'companyId': 'B',
    '_company': 'B',
    '_scope': 'B:W',
    'warehouse_id': 'other',
    'warehouseId': 'other',
    'actor_id': 'other',
    'owner_account_id': 'other',
    'protocol': 'unknown',
    'key': 'short',
  }.entries) {
    test(
      'hide ambiguous or foreign attempt ${entry.key}',
      () => expect(
        view(
          attempts: [
            {...attempt(), entry.key: entry.value},
          ],
        ).entries,
        isEmpty,
      ),
    );
  }
  for (final field in [
    'company_id',
    'warehouse_id',
    'actor_id',
    'key',
    'protocol',
  ]) {
    test(
      'missing $field cannot be attributed to viewer',
      () => expect(
        view(
          attempts: [
            {...attempt(), field: null},
          ],
        ).entries,
        isEmpty,
      ),
    );
  }
  for (final unsafe in [
    'https://host.invalid/?token=secret',
    'key-with-control\nvalue',
    'key-with-rtl-\u202e-value',
    ' spaced-original-key ',
    'key/with/path/secret',
  ]) {
    test(
      'sensitive or unsafe key never becomes display text $unsafe',
      () => expect(
        view(
          attempts: [
            {...attempt(), 'key': unsafe},
          ],
        ).entries,
        isEmpty,
      ),
    );
  }
  test(
    'duplicate original key with another owner is not assigned to viewer',
    () => expect(
      view(
        attempts: [
          attempt(),
          {...attempt(), 'actor_id': 'other'},
        ],
      ).entries,
      isEmpty,
    ),
  );
  test('same-key outbox row is only a local correlation, not success', () {
    final result = view(operations: [operation()]);
    expect(result.entries.length, 2);
    expect(result.entries.last.kind, InventoryReviewKind.outbox);
    expect(result.entries.last.state, InventoryReviewState.pending);
    expect(result.blocked, true);
  });
  for (final entry in {
    'companyId': 'B',
    'company_id': 'B',
    '_company': 'B',
    'warehouseId': 'other',
    'warehouse_id': 'other',
    'idempotencyKey': 'different-key',
    'idempotency_key': 'different-key',
    'actor_id': 'other',
    'owner_account_id': 'other',
  }.entries) {
    test('hide outbox mismatched ${entry.key}', () {
      final body = {
        'companyId': 'A',
        'warehouseId': 'W',
        'idempotencyKey': key,
        entry.key: entry.value,
      };
      expect(view(operations: [operation(body)]).entries.length, 1);
    });
  }
  test(
    'orphan legacy outbox is not assigned to current viewer',
    () =>
        expect(view(attempts: [], operations: [operation()]).entries, isEmpty),
  );
  for (final raw in ['bad-json', '[]', 'null', '{}']) {
    test('invalid payload $raw shows no details but cannot unlock', () {
      final result = view(
        operations: [
          {...operation(), 'payload_json': raw},
        ],
      );
      expect(result.entries.length, 1);
      expect(result.blocked, true);
      expect(result.incomplete, true);
    });
  }
  final states = {
    'review_required': InventoryReviewState.held,
    'response_verified': InventoryReviewState.responseVerified,
    'sending': InventoryReviewState.sending,
    'conflict': InventoryReviewState.conflict,
    'failed': InventoryReviewState.failed,
    'dead_letter': InventoryReviewState.deadLetter,
    'unposted_local': InventoryReviewState.unposted,
    'invented-secret-state': InventoryReviewState.unknown,
  };
  for (final entry in states.entries) {
    test(
      'state is allowlisted rather than raw text ${entry.key}',
      () => expect(
        view(
          attempts: [
            {...attempt(), 'status': entry.key},
          ],
        ).entries.single.state,
        entry.value,
      ),
    );
  }
  Map<String, dynamic> draft() => {
    'company_id': 'A',
    'warehouse_id': 'W',
    'unposted_local': true,
    'posted': false,
    'pending_details': {
      'company_id': 'A',
      'warehouse_id': 'W',
      'idempotency_key': key,
    },
  };
  test(
    'same-key draft remains explicitly unposted without modifying input',
    () {
      final row = draft();
      final original = jsonEncode(row);
      final result = view(movements: [row]);
      expect(result.entries.last.kind, InventoryReviewKind.draft);
      expect(result.entries.last.state, InventoryReviewState.unposted);
      expect(jsonEncode(row), original);
    },
  );
  for (final field in [
    'company_id',
    'warehouse_id',
    'idempotency_key',
    'actor_id',
    'owner_account_id',
  ]) {
    test('draft nested $field mismatch stays hidden', () {
      final row = draft();
      row['pending_details'] = {
        ...(row['pending_details'] as Map),
        field: 'other',
      };
      expect(view(movements: [row]).entries.length, 1);
    });
  }
  for (final posted in [null, true, 0]) {
    test(
      'ambiguous draft posted=$posted is not guessed',
      () => expect(
        view(
          movements: [
            {...draft(), 'posted': posted},
          ],
        ).entries.length,
        1,
      ),
    );
  }
  test('empty scoped projection is not an operational acceptance', () {
    final result = view(attempts: []);
    expect(result.entries, isEmpty);
    expect(result.blocked, false);
  });
}

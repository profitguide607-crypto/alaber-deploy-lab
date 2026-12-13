import 'dart:convert';

import 'inventory_attempt_barrier.dart';

enum InventoryReviewKind { attempt, outbox, draft }

enum InventoryReviewState {
  held,
  responseVerified,
  pending,
  sending,
  conflict,
  failed,
  deadLetter,
  unposted,
  unknown,
}

class InventoryReviewEntry {
  const InventoryReviewEntry(this.key, this.kind, this.state);
  final String key;
  final InventoryReviewKind kind;
  final InventoryReviewState state;
}

/// Deliberately no raw payload, URL, amounts, credentials or other actors' keys.
/// Immutable presentation values; neither a receipt nor authority to release.
class InventoryReviewSnapshot {
  const InventoryReviewSnapshot._(this.entries, this.blocked, this.incomplete);
  final List<InventoryReviewEntry> entries;
  final bool blocked, incomplete;

  static bool _id(Object? value) =>
      value is String &&
      value.isNotEmpty &&
      value.length <= 128 &&
      value == value.trim() &&
      !RegExp(r'[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]').hasMatch(value);

  static bool _key(Object? value) =>
      _id(value) &&
      RegExp(r'^[A-Za-z0-9._:-]{16,128}$').hasMatch(value as String);

  static bool _scope(
    Map<String, dynamic> row,
    String company,
    String warehouse,
  ) {
    bool exact(List<String> names, String expected) {
      final values = names.map((k) => row[k]).where((v) => v != null).toList();
      return values.isNotEmpty && values.every((v) => v == expected);
    }

    return exact(['company_id', 'companyId', '_company'], company) &&
        exact(['warehouse_id', 'warehouseId'], warehouse) &&
        (row['_scope'] == null ||
            row['_scope'] == company ||
            row['_scope'] == '$company:$warehouse');
  }

  static InventoryReviewState _state(Object? raw) => switch (raw) {
    'review_required' => InventoryReviewState.held,
    'response_verified' => InventoryReviewState.responseVerified,
    'pending' => InventoryReviewState.pending,
    'sending' => InventoryReviewState.sending,
    'conflict' => InventoryReviewState.conflict,
    'failed' => InventoryReviewState.failed,
    'dead_letter' => InventoryReviewState.deadLetter,
    'unposted_local' => InventoryReviewState.unposted,
    _ => InventoryReviewState.unknown,
  };

  static InventoryReviewSnapshot project({
    required String actor,
    required String company,
    required String warehouse,
    required List<Map<String, dynamic>> attempts,
    required List<Map<String, dynamic>> movements,
    required List<Map<String, dynamic>> operations,
  }) {
    if (!_id(actor) || !_id(company) || !_id(warehouse)) {
      throw StateError('inventory_review_identity_required');
    }
    final entries = <InventoryReviewEntry>[];
    final own = <String>{};
    var incomplete = false;
    final occurrences = <String, int>{};
    for (final row in attempts) {
      if (_scope(row, company, warehouse) && _key(row['key'])) {
        final key = row['key'] as String;
        occurrences[key] = (occurrences[key] ?? 0) + 1;
      }
    }
    for (final row in attempts) {
      if (!_scope(row, company, warehouse) ||
          row['actor_id'] != actor ||
          (row['owner_account_id'] != null &&
              row['owner_account_id'] != actor) ||
          !_key(row['key']) ||
          row['protocol'] != InventoryAttemptBarrier.protocol ||
          occurrences[row['key']] != 1) {
        incomplete = true;
        continue;
      }
      final key = row['key'] as String;
      own.add(key);
      entries.add(
        InventoryReviewEntry(
          key,
          InventoryReviewKind.attempt,
          _state(row['status']),
        ),
      );
    }
    for (final row in operations) {
      try {
        final raw = jsonDecode(row['payload_json'] as String);
        if (raw is! Map) throw const FormatException();
        final payload = Map<String, dynamic>.from(raw);
        final key = row['operation_id'];
        if (!_key(key) ||
            !own.contains(key) ||
            !_scope(payload, company, warehouse) ||
            ![
              'inventory_receipt',
              'inventory_adjustment',
            ].contains(row['entity_type']) ||
            payload['idempotencyKey'] != key ||
            (payload['idempotency_key'] != null &&
                payload['idempotency_key'] != key) ||
            (payload['owner_account_id'] != null &&
                payload['owner_account_id'] != actor) ||
            (payload['actor_id'] != null && payload['actor_id'] != actor)) {
          incomplete = true;
          continue;
        }
        entries.add(
          InventoryReviewEntry(
            key as String,
            InventoryReviewKind.outbox,
            _state(row['status']),
          ),
        );
      } catch (_) {
        incomplete = true;
      }
    }
    for (final row in movements) {
      final details = row['pending_details'];
      if (details is! Map || details.keys.any((k) => k is! String)) {
        incomplete = true;
        continue;
      }
      final pending = Map<String, dynamic>.from(details);
      final key = pending['idempotency_key'];
      if (!_key(key) ||
          !own.contains(key) ||
          !_scope(row, company, warehouse) ||
          !_scope(pending, company, warehouse) ||
          (pending['actor_id'] != null && pending['actor_id'] != actor) ||
          (pending['owner_account_id'] != null &&
              pending['owner_account_id'] != actor) ||
          (row['actor_id'] != null && row['actor_id'] != actor) ||
          (row['owner_account_id'] != null &&
              row['owner_account_id'] != actor) ||
          row['unposted_local'] != true ||
          row['posted'] != false) {
        incomplete = true;
        continue;
      }
      entries.add(
        InventoryReviewEntry(
          key as String,
          InventoryReviewKind.draft,
          InventoryReviewState.unposted,
        ),
      );
    }
    return InventoryReviewSnapshot._(
      List.unmodifiable(entries),
      InventoryAttemptBarrier.needsReview(
        company: company,
        warehouse: warehouse,
        attempts: attempts,
        movements: movements,
        operations: operations,
      ),
      incomplete,
    );
  }
}

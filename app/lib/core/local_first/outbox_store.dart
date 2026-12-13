import 'dart:convert';
import 'dart:math';

import 'package:sqlite3/common.dart';

import 'canonical_json.dart';

/// Lifecycle of a queued write intent.
///
/// `done` and `dead` are terminal. `dead` is not an error state that disappears:
/// it is a queue item that needs a human decision, which is why it is counted
/// and surfaced instead of being deleted.
abstract final class OutboxState {
  static const pending = 'pending';
  static const inflight = 'inflight';
  static const failed = 'failed';
  static const dead = 'dead';
  static const done = 'done';

  static const terminal = <String>{done, dead};
}

class OutboxEntry {
  const OutboxEntry({
    required this.operationId,
    required this.entityType,
    required this.entityId,
    required this.operation,
    required this.scopeKey,
    required this.payloadJson,
    required this.requestHash,
    required this.version,
    required this.state,
    required this.attempts,
    required this.nextAttemptAtMs,
    required this.createdAtMs,
    this.leaseUntilMs,
    this.lastError,
  });

  final String operationId;
  final String entityType;
  final String entityId;
  final String operation;
  final String scopeKey;
  final String payloadJson;
  final String requestHash;
  final int version;
  final String state;
  final int attempts;
  final int nextAttemptAtMs;
  final int createdAtMs;
  final int? leaseUntilMs;
  final String? lastError;

  Map<String, dynamic> get payload =>
      jsonDecode(payloadJson) as Map<String, dynamic>;

  factory OutboxEntry.fromRow(Map<String, Object?> row) => OutboxEntry(
    operationId: row['operation_id']! as String,
    entityType: row['entity_type']! as String,
    entityId: row['entity_id']! as String,
    operation: row['operation']! as String,
    scopeKey: row['scope_key']! as String,
    payloadJson: row['payload_json']! as String,
    requestHash: row['request_hash']! as String,
    version: (row['version']! as num).toInt(),
    state: row['state']! as String,
    attempts: (row['attempts']! as num).toInt(),
    nextAttemptAtMs: (row['next_attempt_at_ms']! as num).toInt(),
    createdAtMs: (row['created_at_ms']! as num).toInt(),
    leaseUntilMs: (row['lease_until_ms'] as num?)?.toInt(),
    lastError: row['last_error'] as String?,
  );
}

class OutboxCounts {
  const OutboxCounts(this.byState);
  final Map<String, int> byState;

  int operator [](String state) => byState[state] ?? 0;
  int get pendingWrites =>
      this[OutboxState.pending] + this[OutboxState.failed] + this[OutboxState.inflight];
  bool get hasDeadLetters => this[OutboxState.dead] > 0;

  @override
  String toString() => 'OutboxCounts($byState)';
}

/// Durable write-intent queue.
///
/// Every local mutation enqueues exactly one row before it is considered
/// committed. `operation_id` is the primary key, so a retried enqueue with the
/// same id cannot duplicate work — it is a no-op that reports the original.
class OutboxStore {
  OutboxStore(this._db);

  final CommonDatabase _db;

  /// Enqueues a write intent. Returns the operation id actually stored, which is
  /// the caller's id when supplied, so callers can be idempotent themselves.
  String enqueue({
    required String entityType,
    required String entityId,
    required String operation,
    required Map<String, dynamic> payload,
    required String scopeKey,
    String? operationId,
    int version = 1,
    DateTime? now,
  }) {
    _require(entityType, 'entityType');
    _require(entityId, 'entityId');
    _require(operation, 'operation');
    _require(scopeKey, 'scopeKey');
    if (version < 1) throw ArgumentError.value(version, 'version');

    final stamp = (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch;
    final id = operationId ?? _newOperationId();
    final body = canonicalJson(payload);
    final hash = requestHashOf(payload);

    final existing = _db.select(
      'SELECT request_hash FROM lf_outbox WHERE operation_id = ?',
      [id],
    );
    if (existing.isNotEmpty) {
      final storedHash = existing.first['request_hash'] as String;
      if (storedHash != hash) {
        throw StateError(
          'operation_id "$id" was reused with a different payload; '
          'idempotency keys must identify exactly one intent',
        );
      }
      return id;
    }

    _db.execute(
      '''INSERT INTO lf_outbox(
           operation_id, entity_type, entity_id, operation, scope_key,
           payload_json, request_hash, version, state, attempts,
           next_attempt_at_ms, created_at_ms, updated_at_ms)
         VALUES(?,?,?,?,?,?,?,?,'pending',0,?,?,?)''',
      [id, entityType, entityId, operation, scopeKey, body, hash, version, stamp, stamp, stamp],
    );
    return id;
  }

  /// Claims up to [limit] due entries by moving them to `inflight` under a lease.
  ///
  /// The lease is what makes a crash mid-send recoverable: an expired lease is
  /// requeued by [requeueExpiredLeases] instead of blocking the queue forever.
  List<OutboxEntry> claim({
    int limit = 20,
    Duration lease = const Duration(seconds: 30),
    DateTime? now,
  }) {
    if (limit < 1) throw ArgumentError.value(limit, 'limit');
    final reference = (now ?? DateTime.now()).toUtc();
    final stamp = reference.millisecondsSinceEpoch;
    final leaseUntil = reference.add(lease).millisecondsSinceEpoch;

    final due = _db.select(
      '''SELECT * FROM lf_outbox
         WHERE state IN ('pending','failed') AND next_attempt_at_ms <= ?
         ORDER BY created_at_ms ASC, operation_id ASC LIMIT ?''',
      [stamp, limit],
    );
    if (due.isEmpty) return const <OutboxEntry>[];

    final ids = due.map((r) => r['operation_id']! as String).toList();
    final placeholders = List.filled(ids.length, '?').join(',');
    _db.execute('BEGIN IMMEDIATE');
    try {
      _db.execute(
        '''UPDATE lf_outbox SET state='inflight', lease_until_ms=?, updated_at_ms=?
           WHERE state IN ('pending','failed') AND operation_id IN ($placeholders)''',
        [leaseUntil, stamp, ...ids],
      );
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
    return _db
        .select(
          '''SELECT * FROM lf_outbox WHERE operation_id IN ($placeholders)
             AND state='inflight' ORDER BY created_at_ms ASC''',
          ids,
        )
        .map(OutboxEntry.fromRow)
        .toList(growable: false);
  }

  /// Server accepted the write. Terminal.
  void markDone(String operationId, {int? version, DateTime? now}) {
    final stamp = (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch;
    _db.execute(
      '''UPDATE lf_outbox SET state='done', lease_until_ms=NULL, last_error=NULL,
           version=COALESCE(?, version), updated_at_ms=?
         WHERE operation_id=?''',
      [version, stamp, operationId],
    );
  }

  /// Send failed. Returns the resulting state: `failed` while retries remain,
  /// `dead` once [maxAttempts] is reached.
  String markFailed(
    String operationId, {
    required String error,
    required Duration backoff,
    int maxAttempts = 5,
    DateTime? now,
  }) {
    if (maxAttempts < 1) throw ArgumentError.value(maxAttempts, 'maxAttempts');
    final reference = (now ?? DateTime.now()).toUtc();
    final stamp = reference.millisecondsSinceEpoch;
    final rows = _db.select(
      'SELECT attempts FROM lf_outbox WHERE operation_id = ?',
      [operationId],
    );
    if (rows.isEmpty) return OutboxState.dead;
    final attempts = (rows.first['attempts']! as num).toInt() + 1;
    final exhausted = attempts >= maxAttempts;
    final nextState = exhausted ? OutboxState.dead : OutboxState.failed;
    _db.execute(
      '''UPDATE lf_outbox SET state=?, attempts=?, lease_until_ms=NULL,
           next_attempt_at_ms=?, last_error=?, updated_at_ms=?
         WHERE operation_id=?''',
      [
        nextState,
        attempts,
        reference.add(backoff).millisecondsSinceEpoch,
        error.length > 500 ? error.substring(0, 500) : error,
        stamp,
        operationId,
      ],
    );
    return nextState;
  }

  /// Requeues entries whose lease expired because the process died mid-send.
  /// Attempts are not incremented: the send never proved anything.
  int requeueExpiredLeases({DateTime? now}) {
    final stamp = (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch;
    final rows = _db.select(
      "SELECT operation_id FROM lf_outbox WHERE state='inflight' AND lease_until_ms <= ?",
      [stamp],
    );
    if (rows.isEmpty) return 0;
    _db.execute(
      '''UPDATE lf_outbox SET state='pending', lease_until_ms=NULL, next_attempt_at_ms=?
         WHERE state='inflight' AND lease_until_ms <= ?''',
      [stamp, stamp],
    );
    return rows.length;
  }

  OutboxCounts counts() {
    final rows = _db.select(
      'SELECT state, COUNT(*) AS n FROM lf_outbox GROUP BY state',
    );
    return OutboxCounts({
      for (final row in rows) row['state']! as String: (row['n']! as num).toInt(),
    });
  }

  List<OutboxEntry> deadLetters({int limit = 50}) => _db
      .select(
        "SELECT * FROM lf_outbox WHERE state='dead' ORDER BY updated_at_ms DESC LIMIT ?",
        [limit],
      )
      .map(OutboxEntry.fromRow)
      .toList(growable: false);

  /// Human decision to retry a dead letter. Attempts reset to 0 so the entry
  /// gets a full retry budget rather than dying again on the next failure.
  void revive(String operationId, {DateTime? now}) {
    final stamp = (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch;
    _db.execute(
      '''UPDATE lf_outbox SET state='pending', attempts=0, lease_until_ms=NULL,
           next_attempt_at_ms=?, updated_at_ms=? WHERE operation_id=? AND state='dead' ''',
      [stamp, stamp, operationId],
    );
  }

  /// Exponential backoff: 2s, 4s, 8s, 16s capped at 5 minutes.
  /// Capped so a device that was offline for a day reconnects with an immediate
  /// send instead of waiting hours.
  static Duration backoffFor(int attempts) {
    final base = 2 << (min(attempts, 8));
    final seconds = min(base, 300);
    return Duration(seconds: seconds);
  }

  static String _newOperationId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return 'op_${bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join()}';
  }

  static void _require(String value, String name) {
    if (value.trim().isEmpty) throw ArgumentError.value(value, name);
    if (RegExp(r'[\x00-\x1F\x7F]').hasMatch(value)) {
      throw ArgumentError.value(value, name);
    }
  }
}

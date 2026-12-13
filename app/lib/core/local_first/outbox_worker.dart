import 'dart:async';

import 'outbox_store.dart';

/// Outcome of one send attempt, mapped from whatever the transport speaks.
enum OutboxSendStatus { applied, conflict, retryable, permanent, auth }

class OutboxSendResult {
  const OutboxSendResult.applied({this.serverVersion})
    : status = OutboxSendStatus.applied,
      message = null,
      serverPayload = null;

  const OutboxSendResult.conflict({
    required this.serverPayload,
    required this.serverVersion,
    this.message,
  }) : status = OutboxSendStatus.conflict;

  const OutboxSendResult.retryable(String this.message)
    : status = OutboxSendStatus.retryable,
      serverPayload = null,
      serverVersion = null;

  const OutboxSendResult.permanent(String this.message)
    : status = OutboxSendStatus.permanent,
      serverPayload = null,
      serverVersion = null;

  const OutboxSendResult.auth(String this.message)
    : status = OutboxSendStatus.auth,
      serverPayload = null,
      serverVersion = null;

  final OutboxSendStatus status;
  final String? message;
  final Map<String, dynamic>? serverPayload;
  final int? serverVersion;
}

abstract class OutboxTransport {
  /// Sends one queued intent. Implementations must never throw for a *server*
  /// answer — they return a result. Throwing is reserved for programming errors.
  Future<OutboxSendResult> send(OutboxEntry entry);
}

/// What one drain pass accomplished. Reported so the UI can say
/// "3 pending, 1 dead letter" instead of a spinner that never resolves.
class DrainReport {
  const DrainReport({
    required this.sent,
    required this.failed,
    required this.deadLettered,
    required this.conflicts,
    required this.requeued,
    required this.stoppedOnAuth,
  });

  final int sent;
  final int failed;
  final int deadLettered;
  final int conflicts;
  final int requeued;
  final bool stoppedOnAuth;

  bool get isClean => failed == 0 && deadLettered == 0 && conflicts == 0;

  @override
  String toString() =>
      'DrainReport(sent: $sent, failed: $failed, dead: $deadLettered, '
      'conflicts: $conflicts, requeued: $requeued, authStop: $stoppedOnAuth)';
}

/// Drains the outbox in order, one entry at a time.
///
/// Sequential on purpose: these are accounting writes, and applying line 3
/// before line 2 on the server would produce a momentarily unbalanced ledger.
/// Throughput is not the constraint here — correctness is.
class OutboxWorker {
  OutboxWorker({
    required this._store,
    required this._transport,
    this.maxAttempts = 5,
    this.lease = const Duration(seconds: 30),
    this.batchSize = 20,
    DateTime Function()? clock,
  }) : _clock = clock ?? (() => DateTime.now().toUtc());

  final OutboxStore _store;
  final OutboxTransport _transport;
  final DateTime Function() _clock;
  final int maxAttempts;
  final Duration lease;
  final int batchSize;

  Future<DrainReport> drain() async {
    var sent = 0;
    var failed = 0;
    var dead = 0;
    var conflicts = 0;
    var authStop = false;

    final requeued = _store.requeueExpiredLeases(now: _clock());
    final batch = _store.claim(limit: batchSize, lease: lease, now: _clock());

    for (final entry in batch) {
      OutboxSendResult result;
      try {
        result = await _transport.send(entry);
      } catch (error) {
        // A thrown error from the transport is a network/codec failure: retryable.
        result = OutboxSendResult.retryable('$error');
      }

      switch (result.status) {
        case OutboxSendStatus.applied:
          _store.markDone(entry.operationId, version: result.serverVersion, now: _clock());
          sent++;
        case OutboxSendStatus.conflict:
          conflicts++;
          _store.markFailed(
            entry.operationId,
            error: 'conflict: ${result.message ?? 'server rejected version'}',
            // Conflicts are not transient; park them with a long backoff so the
            // resolver, not the retry loop, decides what happens next.
            backoff: const Duration(hours: 24),
            maxAttempts: maxAttempts,
            now: _clock(),
          );
        case OutboxSendStatus.auth:
          authStop = true;
          // Do not burn attempts on an expired token; requeue immediately and
          // stop the pass so the caller can refresh credentials.
          _store.markFailed(
            entry.operationId,
            error: 'auth: ${result.message ?? 'unauthorized'}',
            backoff: Duration.zero,
            maxAttempts: maxAttempts,
            now: _clock(),
          );
          return DrainReport(
            sent: sent,
            failed: failed,
            deadLettered: dead,
            conflicts: conflicts,
            requeued: requeued,
            stoppedOnAuth: authStop,
          );
        case OutboxSendStatus.retryable:
          failed++;
          final state = _store.markFailed(
            entry.operationId,
            error: result.message ?? 'retryable failure',
            backoff: OutboxStore.backoffFor(entry.attempts),
            maxAttempts: maxAttempts,
            now: _clock(),
          );
          if (state == OutboxState.dead) dead++;
        case OutboxSendStatus.permanent:
          failed++;
          // A permanent rejection (validation, forbidden) will fail identically
          // forever. Dead-letter it now rather than five identical round trips.
          final state = _store.markFailed(
            entry.operationId,
            error: 'permanent: ${result.message ?? 'rejected'}',
            backoff: Duration.zero,
            maxAttempts: 1,
            now: _clock(),
          );
          if (state == OutboxState.dead) dead++;
      }
    }

    return DrainReport(
      sent: sent,
      failed: failed,
      deadLettered: dead,
      conflicts: conflicts,
      requeued: requeued,
      stoppedOnAuth: authStop,
    );
  }

  /// Drains repeatedly until the queue has nothing due. Bounded by [maxPasses]
  /// so a poison entry that keeps returning `retryable` cannot spin forever.
  Future<DrainReport> drainUntilEmpty({int maxPasses = 10}) async {
    var sent = 0, failed = 0, dead = 0, conflicts = 0, requeued = 0;
    var passes = 0;
    while (passes < maxPasses) {
      final report = await drain();
      sent += report.sent;
      failed += report.failed;
      dead += report.deadLettered;
      conflicts += report.conflicts;
      requeued += report.requeued;
      passes++;
      if (report.sent == 0 && report.failed == 0 && report.conflicts == 0) break;
      if (report.stoppedOnAuth) break;
    }
    return DrainReport(
      sent: sent,
      failed: failed,
      deadLettered: dead,
      conflicts: conflicts,
      requeued: requeued,
      stoppedOnAuth: false,
    );
  }
}

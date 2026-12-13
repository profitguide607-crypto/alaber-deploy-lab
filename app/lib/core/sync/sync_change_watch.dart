import 'dart:async';

import 'package:dio/dio.dart';

/// Cancellable, bounded long-poll wake-up only. The existing SyncEngine owns
/// outbox delivery, durable cursors, retries, deduplication and conflicts.
class SyncChangeWatch {
  SyncChangeWatch({
    required this.allowed,
    required this.cursor,
    required this.waitForChange,
    required this.synchronize,
  });
  final bool Function() allowed;
  final String Function() cursor;
  final Future<bool> Function(String cursor, CancelToken cancel) waitForChange;
  final Future<void> Function() synchronize;
  Timer? _next, _policyTimer;
  CancelToken? _request;
  bool _disposed = false, _started = false, _unsupported = false;
  int _failures = 0;
  String status = 'idle';

  void start() {
    if (_disposed || _started) return;
    _started = true;
    _policyTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!allowed()) _request?.cancel('sync_watch_policy_changed');
    });
    _schedule(Duration.zero);
  }

  void _schedule(Duration delay) {
    if (_disposed || _unsupported) return;
    _next?.cancel();
    _next = Timer(delay, _cycle);
  }

  Future<void> _cycle() async {
    if (_disposed || _unsupported) return;
    if (!allowed()) {
      status = 'paused_by_policy';
      _schedule(const Duration(seconds: 1));
      return;
    }
    final cancel = CancelToken();
    _request = cancel;
    var delay = const Duration(milliseconds: 250);
    try {
      status = 'waiting';
      final changed = await waitForChange(cursor(), cancel);
      if (_disposed || cancel.isCancelled || !allowed()) return;
      if (changed) {
        status = 'synchronizing';
        await synchronize();
        // Never hot-loop a retained conflict or a pull that made no progress.
        delay = const Duration(seconds: 1);
      }
      _failures = 0;
      status = 'connected';
    } on DioException catch (error) {
      if ([401, 403, 404, 405].contains(error.response?.statusCode)) {
        _unsupported = true;
        _policyTimer?.cancel();
        status = 'periodic_fallback';
      } else if (!cancel.isCancelled) {
        delay = _retry();
      }
    } catch (_) {
      if (!cancel.isCancelled) delay = _retry();
    } finally {
      if (identical(_request, cancel)) _request = null;
      _schedule(delay);
    }
  }

  Duration _retry() {
    _failures = (_failures + 1).clamp(1, 5);
    status = 'reconnecting';
    return Duration(seconds: 1 << _failures); // 2..32 s, one request only.
  }

  void dispose() {
    _disposed = true;
    _next?.cancel();
    _policyTimer?.cancel();
    _request?.cancel('sync_watch_disposed');
    _next = _policyTimer = null;
    status = 'disposed';
  }
}

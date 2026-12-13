/// One screen's explicit product/price/publish command boundary. This is not
/// durable idempotency, a payment controller, an outbox or a metadata autosave.
class CatalogCommandAttempt {
  bool busy = false, reviewRequired = false, _disposed = false;
  bool get blocked => _disposed || busy || reviewRequired;
  void dispose() => _disposed = true;

  Future<Map<String, dynamic>?> run({
    required bool Function() isCurrent,
    required Future<Map<String, dynamic>> Function() action,
  }) async {
    if (blocked) return null;
    busy = true;
    bool current() {
      try {
        return !_disposed && isCurrent();
      } catch (_) {
        return false;
      }
    }

    try {
      if (!current()) throw StateError('catalogue_command_context_changed');
      final row = await action();
      if (!current()) throw StateError('catalogue_command_context_changed');
      // Repository returns exact action-specific acknowledgements; never treat
      // a stale pending cache as an acknowledged price/publication.
      for (final key in ['local_pending', 'pending']) {
        if (row[key] != null && row[key] != false && row[key] != 0) {
          throw StateError('catalogue_command_unconfirmed');
        }
      }
      return row;
    } catch (_) {
      reviewRequired = true;
      rethrow;
    } finally {
      busy = false;
    }
  }
}

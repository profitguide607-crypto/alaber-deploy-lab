part of 'local_database.dart';

extension LocalDatabaseCache on LocalDatabase {
  CachedJson? readJsonCache(
    String key, {
    DateTime? now,
    Duration maxStale = catalogCacheMaxStale,
  }) {
    final row = _database.select(
      'SELECT payload_json,fetched_at_ms,expires_at_ms FROM cache_entries WHERE cache_key=?',
      [key],
    ).firstOrNull;
    if (row == null) return null;
    final fetchedAt = DateTime.fromMillisecondsSinceEpoch(
      (row['fetched_at_ms'] as num).toInt(),
      isUtc: true,
    );
    final current = (now ?? DateTime.now()).toUtc();
    if (current.difference(fetchedAt) > maxStale) {
      if (!isMaintenanceActive) {
        try {
          deleteCache(key);
        } on LocalWriteBlocked {
          /* Read stays read-only. */
        }
      }
      return null;
    }
    return CachedJson(
      value: jsonDecode(row['payload_json'] as String),
      fetchedAt: fetchedAt,
      isStale:
          current.millisecondsSinceEpoch >
          (row['expires_at_ms'] as num).toInt(),
    );
  }

  void pruneCache({DateTime? now, Duration maxStale = catalogCacheMaxStale}) {
    _assertWriteAllowed();
    final cutoff = (now ?? DateTime.now()).toUtc().subtract(maxStale);
    _database.execute('DELETE FROM cache_entries WHERE fetched_at_ms < ?', [
      cutoff.millisecondsSinceEpoch,
    ]);
  }

  void deleteCache(String key) {
    _assertWriteAllowed();
    _database.execute('DELETE FROM cache_entries WHERE cache_key=?', [key]);
  }
}

part of 'local_database.dart';

/// Informational only: this report never clears quarantine or chooses a server.
extension LocalDatabaseRestoreReview on LocalDatabase {
  Map<String, Object?> inspectRestoreQuarantine() {
    _requireMaintenance();
    final states = <String, int>{};
    for (final row in _database.select(
      'SELECT status,COUNT(*) AS n FROM sync_operations GROUP BY status',
    )) {
      states[row['status'] as String] = row['n'] as int;
    }
    final conflicts =
        _database
                .select(
                  'SELECT COUNT(*) AS n FROM sync_conflicts WHERE resolved_at_ms IS NULL',
                )
                .single['n']
            as int;
    return {
      'required': requiresRestoreReview,
      'lastRestoreAt': syncMetadata('last_sqlite_restore_at'),
      'pendingOrUncertain': states.entries
          .where((e) => e.key != SyncOperationStatus.applied)
          .fold<int>(0, (n, e) => n + e.value),
      'states': states,
      'unresolvedConflicts': conflicts,
      'automaticReconnectAllowed': false,
    };
  }
}

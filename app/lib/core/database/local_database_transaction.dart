part of 'local_database.dart';

int _savepointSequence = 0;

/// Synchronous, nestable atomic work. Never pass an async callback.
extension LocalDatabaseTransaction on LocalDatabase {
  T transaction<T>(T Function() work) {
    _assertWriteAllowed();
    final name = 'local_atomic_${++_savepointSequence}';
    _database.execute('SAVEPOINT $name');
    final permit = _SyncWritePermit(this);
    try {
      final result = runZoned<T>(
        work,
        zoneValues: {_transactionZoneKey: permit},
      );
      if (result is Future) throw StateError('async_transaction_not_supported');
      _database.execute('RELEASE SAVEPOINT $name');
      return result;
    } catch (_) {
      _database.execute('ROLLBACK TO SAVEPOINT $name');
      _database.execute('RELEASE SAVEPOINT $name');
      rethrow;
    } finally {
      permit.active = false;
    }
  }
}

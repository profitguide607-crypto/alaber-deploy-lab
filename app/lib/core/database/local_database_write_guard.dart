part of 'local_database.dart';

final Object _maintenanceZoneKey = Object();
final Object _deferredWriteZoneKey = Object();
final Object _transactionZoneKey = Object();

class LocalWriteBlocked extends StateError {
  LocalWriteBlocked(super.reason);
}

class _WriteContext {
  const _WriteContext(this.database, this.token, [this.isCurrent]);
  final LocalDatabase database;
  final Object token;
  final bool Function()? isCurrent;
}

class _SyncWritePermit {
  _SyncWritePermit(this.database);
  final LocalDatabase database;
  bool active = true;
}

extension LocalDatabaseWriteGuard on LocalDatabase {
  void _assertWriteAllowed() {
    if (_closed) throw LocalWriteBlocked('local_database_closed');
    final transactionPermit =
        Zone.current[_transactionZoneKey] as _SyncWritePermit?;
    if (transactionPermit != null &&
        (!identical(transactionPermit.database, this) ||
            !transactionPermit.active)) {
      throw LocalWriteBlocked('synchronous_transaction_context_expired');
    }
    final permit = Zone.current[_maintenanceZoneKey] as _WriteContext?;
    if (permit != null) {
      if (!identical(permit.database, this) ||
          !identical(permit.token, _maintenanceLease)) {
        throw LocalWriteBlocked('maintenance_capability_expired');
      }
      return;
    }
    final deferred = Zone.current[_deferredWriteZoneKey] as _WriteContext?;
    if (deferred != null &&
        (!identical(deferred.database, this) ||
            !identical(deferred.token, _networkFenceToken) ||
            !_isContextCurrent(deferred))) {
      throw LocalWriteBlocked('deferred_write_generation_changed');
    }
    if (isMaintenanceActive) {
      throw LocalWriteBlocked('local_write_blocked_during_maintenance');
    }
  }

  bool _isContextCurrent(_WriteContext context) {
    try {
      return context.isCurrent?.call() ?? true;
    } catch (_) {
      return false;
    }
  }

  /// Capability is limited to the live lease and inherited only by this work.
  /// Late child futures lose their authority when the maintenance lease ends.
  Future<T> runMaintenanceWork<T>(Object lease, Future<T> Function() work) {
    if (_closed || !identical(lease, _maintenanceLease)) {
      throw LocalWriteBlocked('invalid_maintenance_capability');
    }
    return runZoned<Future<T>>(
      work,
      zoneValues: {
        _maintenanceZoneKey: _WriteContext(this, lease),
        _deferredWriteZoneKey: null,
      },
    );
  }

  /// Wrap before awaiting remote work; low-level mutators recheck on commit.
  /// No alternate SQLite, queue or delayed automatic write is created.
  Future<T> guardDeferredWrites<T>(
    Future<T> Function() work, {
    bool Function()? isCurrent,
  }) {
    _assertWriteAllowed();
    if (isMaintenanceActive) {
      throw LocalWriteBlocked('deferred_refresh_not_allowed_in_maintenance');
    }
    final inherited = Zone.current[_deferredWriteZoneKey] as _WriteContext?;
    final token = inherited != null && identical(inherited.database, this)
        ? inherited.token
        : _networkFenceToken;
    bool current() =>
        (inherited == null || _isContextCurrent(inherited)) &&
        (isCurrent?.call() ?? true);
    return runZoned<Future<T>>(
      () async {
        _assertWriteAllowed();
        final result = await work();
        _assertWriteAllowed();
        return result;
      },
      zoneValues: {_deferredWriteZoneKey: _WriteContext(this, token, current)},
    );
  }

  /// Only the pre-maintenance sender may release an uncertain acknowledgement.
  /// Never applies remote data, changes an operation ID or advances a cursor.
  void releaseInterruptedSyncSend(String id, Object previousFence) {
    if (_closed ||
        !isMaintenanceActive ||
        !identical(previousFence, _interruptedNetworkFence)) {
      return;
    }
    _database.execute(
      '''UPDATE sync_operations SET status=?, last_error=?, lease_until_ms=NULL,
      next_attempt_at_ms=NULL, updated_at_ms=? WHERE operation_id=? AND status=?''',
      [
        SyncOperationStatus.pending,
        'maintenance_interrupted_acknowledgement',
        DateTime.now().toUtc().millisecondsSinceEpoch,
        id,
        SyncOperationStatus.sending,
      ],
    );
  }
}

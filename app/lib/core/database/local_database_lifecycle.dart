part of 'local_database.dart';

extension LocalDatabaseLifecycle on LocalDatabase {
  bool get isClosed => _closed;
  Object get networkFenceToken => _networkFenceToken;
  void close() {
    if (_closed) return;
    _closed = true;
    _networkFenceToken = Object();
    unawaited(_maintenanceUpdates.cancel());
    closeLocalDatabase(_database);
  }
}

// Register cancellation before awaiting platform opening; a disposed provider
// must not leave an orphaned SQLite connection or VFS owning the workspace.
final localDatabaseProvider = FutureProvider<LocalDatabase>((ref) async {
  var disposed = false;
  LocalDatabase? opened;
  ref.onDispose(() {
    disposed = true;
    opened?.close();
  });
  final database = await LocalDatabase.open();
  if (disposed) {
    database.close();
    throw StateError('تم إلغاء فتح مساحة العمل');
  }
  opened = database;
  return database;
});

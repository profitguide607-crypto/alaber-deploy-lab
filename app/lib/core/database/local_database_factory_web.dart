import 'dart:async';

import 'package:sqlite3/wasm.dart' hide IndexedDbFileSystem;

import 'indexeddb_vfs/batched_indexeddb.dart';

import 'web_workspace_lock.dart';
import 'workspace_access_error.dart';
import 'bounded_resource_open.dart';

WasmSqlite3? _activeSqlite;
BatchedIndexedDbFileSystem? _activeFileSystem;
CommonDatabase? _activeDatabase;
bool _opening = false;
Future<void> _pendingClose = Future<void>.value();
WorkspaceAccessError? _terminalOpenFailure;

/// A blocked browser open must not keep sign-in loading forever. Timeout is
/// fail-closed for this page: it neither steals the lock nor opens another DB.
Future<CommonDatabase> openLocalDatabase() {
  if (_terminalOpenFailure case final error?) return Future.error(error);
  return boundedResourceOpen(
    open: _openLocalDatabase,
    timeout: const Duration(seconds: 90),
    timeoutError: () => _terminalOpenFailure = WorkspaceAccessError(
      WorkspaceAccessError.openTimedOut,
    ),
    disposeLate: closeLocalDatabase,
    lateDisposeError: (_, _) {
      _terminalOpenFailure = WorkspaceAccessError(
        WorkspaceAccessError.openCleanupFailed,
      );
    },
  );
}

/// One page owns the real IndexedDB workspace. Reopening after provider
/// invalidation first flushes/closes the old VFS; no second business DB path.
Future<CommonDatabase> _openLocalDatabase() async {
  if (_opening || _activeDatabase != null) {
    throw StateError('توجد قاعدة محلية نشطة؛ لا يسمح باتصال موازٍ');
  }
  _opening = true;
  WasmSqlite3? sqlite;
  BatchedIndexedDbFileSystem? fileSystem;
  try {
    await acquireWebWorkspaceLock();
    await _pendingClose;
    sqlite = await WasmSqlite3.loadFromUrlString(
      Uri.base.resolve('sqlite3.wasm').toString(),
    );
    fileSystem = await BatchedIndexedDbFileSystem.open(
      dbName: 'alaber_read_cache',
    );
    sqlite.registerVirtualFileSystem(fileSystem, makeDefault: true);
    final database = sqlite.open('/alaber_read_cache.sqlite', uri: true);
    _activeSqlite = sqlite;
    _activeFileSystem = fileSystem;
    _activeDatabase = database;
    return database;
  } catch (_) {
    if (fileSystem != null) {
      await fileSystem.close();
      sqlite?.unregisterVirtualFileSystem(fileSystem);
    }
    rethrow;
  } finally {
    _opening = false;
  }
}

CommonSqlite3 localDatabaseSqliteEngine() =>
    _activeSqlite ?? (throw StateError('Local database has not been opened'));

Future<void> flushLocalDatabase() async {
  final fs = _activeFileSystem;
  if (fs == null) throw StateError('لا توجد قاعدة نشطة لحفظها');
  // IndexedDB flush only waits for the work scheduled before each call.
  await fs.flush();
  await fs.flush();
}

void closeLocalDatabase(CommonDatabase database) {
  if (!identical(database, _activeDatabase)) {
    throw StateError('اتصال غير مطابق لمساحة العمل');
  }
  database.close();
  final fs = _activeFileSystem!;
  final sqlite = _activeSqlite!;
  _activeDatabase = null;
  _activeFileSystem = null;
  _activeSqlite = null;
  _pendingClose = () async {
    await fs.flush();
    await fs.flush();
    await fs.close();
    sqlite.unregisterVirtualFileSystem(fs);
  }();
  // Observe errors without replacing the failed barrier: reopening must fail
  // closed on failed persistence, never silently open a second memory mirror.
  unawaited(
    _pendingClose.then<void>((_) {}, onError: (Object _, StackTrace _) {}),
  );
}

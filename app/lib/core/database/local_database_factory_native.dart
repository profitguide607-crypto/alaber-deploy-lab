import 'dart:io';
import 'dart:isolate';
import 'dart:ui' show IsolateNameServer;

import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/common.dart';
import 'package:sqlite3/sqlite3.dart';

const _ownerName = 'alaber.primary_local_database.owner.v1';
CommonDatabase? _activeDatabase;
RandomAccessFile? _workspaceLock;
ReceivePort? _ownerPort;
bool _opening = false;
bool _closeFailed = false;

Future<CommonDatabase> openLocalDatabase() async {
  if (_opening || _activeDatabase != null || _closeFailed) {
    throw StateError('توجد مساحة عمل نشطة أو خطأ إغلاق؛ لا يسمح بقاعدة موازية');
  }
  _opening = true;
  RandomAccessFile? lock;
  CommonDatabase? database;
  final port = ReceivePort();
  try {
    // POSIX file locks alone are process-scoped and do not exclude isolates.
    // Reserve the Flutter isolate mapping before any await or file operation.
    if (!IsolateNameServer.registerPortWithName(port.sendPort, _ownerName)) {
      throw StateError(
        'مساحة العمل محجوزة في نافذة أو isolate آخر؛ أغلقه أولاً',
      );
    }
    _ownerPort = port;
    final directory = await getApplicationSupportDirectory();
    await directory.create(recursive: true);
    final prefix =
        '${directory.path}${Platform.pathSeparator}alaber_read_cache';
    // Never truncate/delete this inode; the lock is advisory, not a second DB.
    lock = await File('$prefix.workspace.lock').open(mode: FileMode.append);
    await lock.lock(FileLock.exclusive);
    database = sqlite3.open('$prefix.sqlite', uri: true);
    database.execute('PRAGMA busy_timeout=0');
    database.execute('PRAGMA locking_mode=EXCLUSIVE');
    // Establish SQLite's own connection-level exclusivity before schema init.
    database.execute('BEGIN EXCLUSIVE');
    database.execute('COMMIT');
    _workspaceLock = lock;
    _activeDatabase = database;
    return database;
  } catch (_) {
    // Do not release the owner capability if closing an opened DB fails.
    try {
      database?.close();
      await lock?.close();
      _releaseOwner(port);
    } catch (_) {
      _closeFailed = true;
      rethrow;
    }
    rethrow;
  } finally {
    _opening = false;
  }
}

void _releaseOwner(ReceivePort port) {
  if (IsolateNameServer.lookupPortByName(_ownerName) == port.sendPort) {
    IsolateNameServer.removePortNameMapping(_ownerName);
  }
  port.close();
  if (identical(_ownerPort, port)) _ownerPort = null;
}

CommonSqlite3 localDatabaseSqliteEngine() => sqlite3;
Future<void> flushLocalDatabase() async {
  if (_closeFailed) throw StateError('تعذر اعتماد حفظ مساحة العمل');
  // Native SQLite commits synchronously; no shadow connection is opened here.
}

void closeLocalDatabase(CommonDatabase database) {
  if (!identical(database, _activeDatabase)) {
    // Test-provided memory handles never own the real workspace lock.
    database.close();
    return;
  }
  try {
    database.close();
    _workspaceLock?.closeSync();
    _workspaceLock = null;
    _activeDatabase = null;
    final owner = _ownerPort;
    if (owner != null) _releaseOwner(owner);
  } catch (_) {
    _closeFailed = true;
    rethrow;
  }
}

import 'dart:math';
import 'dart:typed_data';

import 'package:sqlite3/common.dart';

import 'local_database_factory.dart';

/// A short-lived snapshot file, never a parallel business store or a fixture DB.
/// The caller must not await while a connection or ATTACH refers to this file.
T withSnapshotFile<T>(
  T Function(CommonSqlite3 engine, InMemoryFileSystem fs, String uri) work,
) {
  final engine = localDatabaseSqliteEngine();
  final name =
      'backup_${List.generate(16, (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';
  final fs = InMemoryFileSystem(name: name);
  engine.registerVirtualFileSystem(fs);
  try {
    final result = work(engine, fs, 'file:/snapshot.sqlite?vfs=$name');
    if (result is Future) {
      throw StateError('Snapshot scope must be synchronous');
    }
    return result;
  } finally {
    engine.unregisterVirtualFileSystem(fs);
    for (final bytes in fs.fileData.values) {
      bytes?.fillRange(0, bytes.length, 0);
    }
    fs.fileData.clear();
  }
}

Uint8List snapshotBytes(InMemoryFileSystem fs, {required int maxBytes}) {
  final bytes = fs.fileData['/snapshot.sqlite'];
  if (bytes == null || bytes.isEmpty || bytes.length > maxBytes) {
    throw const FormatException('حجم قاعدة النسخة غير صالح');
  }
  return Uint8List.fromList(bytes);
}

void writeSnapshotFile(InMemoryFileSystem fs, Uint8List bytes) {
  final file = fs
      .xOpen(
        Sqlite3Filename('/snapshot.sqlite'),
        SqlFlag.SQLITE_OPEN_CREATE | SqlFlag.SQLITE_OPEN_READWRITE,
      )
      .file;
  try {
    file.xWrite(bytes, 0);
    file.xTruncate(bytes.length);
  } finally {
    file.xClose();
  }
}

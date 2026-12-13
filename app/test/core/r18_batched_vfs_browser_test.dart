@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:typed_data';

import 'package:app/core/database/indexeddb_vfs/batched_indexeddb.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/wasm.dart';
import 'package:web/web.dart' as web;

// These tests use synthetic VFS bytes, not SQLite/business records. Their unique
// test-only database is never the application workspace or any company database.
void main() {
  Future<T> request<T extends JSAny?>(web.IDBRequest q) {
    final promise = JSPromise<T>(
      ((JSFunction ok, JSFunction bad) {
        q.onsuccess = ((web.Event _) => ok.callAsFunction(null, q.result)).toJS;
        q.onerror = ((web.Event _) => bad.callAsFunction(null, q.error)).toJS;
      }).toJS,
    );
    return promise.toDart;
  }

  const flags = SqlFlag.SQLITE_OPEN_CREATE | SqlFlag.SQLITE_OPEN_READWRITE;
  test('paged adapter reads >256 upstream-format blocks and persists compatible writes', () async {
    final name = 'r18-vfs-bytes-${DateTime.now().microsecondsSinceEpoch}';
    final original = await IndexedDbFileSystem.open(dbName: name);
    final originalFile = original.xOpen(Sqlite3Filename('/bytes'), flags).file;
    originalFile.xWrite(Uint8List.fromList([1, 2, 3]), 0);
    originalFile.xClose();
    await original.flush();
    await original.close();
    final db = await request<web.IDBDatabase>(
      web.window.indexedDB.open(name, 1),
    );
    const length = 257 * 4096 + 7;
    try {
      final tx = db.transaction(
        ['files'.toJS, 'blocks'.toJS].toJS,
        'readwrite',
      );
      final completion = JSPromise<JSAny?>(
        ((JSFunction ok, JSFunction bad) {
          tx.oncomplete = ((web.Event _) => ok.callAsFunction(null, null)).toJS;
          tx.onabort = ((web.Event _) => bad.callAsFunction(
            null,
            tx.error,
          )).toJS;
        }).toJS,
      ).toDart;
      final id = 1.toJS;
      tx
          .objectStore('files')
          .put({'name': '/bytes', 'length': length}.jsify(), id);
      for (var offset = 0; offset < length; offset += 4096) {
        final bytes = Uint8List(4096);
        for (var i = 0; i < bytes.length; i++) {
          bytes[i] = (offset + i) % 251;
        }
        tx.objectStore('blocks').put(bytes.buffer.toJS, [id, offset.toJS].toJS);
      }
      await completion;
    } finally {
      db.close();
    }
    final batched = await BatchedIndexedDbFileSystem.open(dbName: name);
    final file = batched.xOpen(Sqlite3Filename('/bytes'), flags).file;
    final bytes = Uint8List(length);
    file.xRead(bytes, 0);
    expect(file.xFileSize(), length);
    for (var i = 0; i < bytes.length; i++) {
      expect(bytes[i], i % 251);
    }
    file.xWrite(Uint8List.fromList([11, 12, 13]), 4095);
    file.xTruncate(8193);
    file.xClose();
    await batched.flush();
    await batched.close();
    final compatible = await IndexedDbFileSystem.open(dbName: name);
    final reopened = compatible.xOpen(Sqlite3Filename('/bytes'), flags).file;
    expect(reopened.xFileSize(), 8193);
    final patch = Uint8List(3);
    reopened.xRead(patch, 4095);
    expect(patch, [11, 12, 13]);
    reopened.xClose();
    await compatible.close();
    await request<JSAny?>(web.window.indexedDB.deleteDatabase(name));
  }, timeout: const Timeout(Duration(minutes: 3)));

  Future<String> storedBlock(JSAny data, int declaredLength) async {
    final name =
        'r18-vfs-legacy-bytes-${DateTime.now().microsecondsSinceEpoch}';
    final seed = await IndexedDbFileSystem.open(dbName: name);
    final file = seed.xOpen(Sqlite3Filename('/bytes'), flags).file;
    file.xWrite(Uint8List(3), 0);
    file.xClose();
    await seed.flush();
    await seed.close();
    final db = await request<web.IDBDatabase>(
      web.window.indexedDB.open(name, 1),
    );
    final tx = db.transaction(['files'.toJS, 'blocks'.toJS].toJS, 'readwrite');
    final completion = JSPromise<JSAny?>(
      ((JSFunction ok, JSFunction bad) {
        tx.oncomplete = ((web.Event _) => ok.callAsFunction(null, null)).toJS;
        tx.onabort = ((web.Event _) => bad.callAsFunction(null, tx.error)).toJS;
      }).toJS,
    ).toDart;
    tx
        .objectStore('files')
        .put({'name': '/bytes', 'length': declaredLength}.jsify(), 1.toJS);
    tx.objectStore('blocks').put(data, [1.toJS, 0.toJS].toJS);
    await completion;
    db.close();
    return name;
  }

  test('legacy Blob and partial final block remain compatible', () async {
    final data = Uint8List.fromList([31, 32, 33]);
    final name = await storedBlock(web.Blob([data.buffer.toJS].toJS), 3);
    final fs = await BatchedIndexedDbFileSystem.open(dbName: name);
    final file = fs.xOpen(Sqlite3Filename('/bytes'), flags).file;
    final out = Uint8List(3);
    file.xRead(out, 0);
    expect(out, [31, 32, 33]);
    file.xClose();
    await fs.close();
    await request<JSAny?>(web.window.indexedDB.deleteDatabase(name));
  });
  test(
    'truncated stored content fails closed and releases failed reader',
    () async {
      final name = await storedBlock(Uint8List(1).buffer.toJS, 3);
      await expectLater(
        BatchedIndexedDbFileSystem.open(dbName: name),
        throwsStateError,
      );
      // Deletion of ONLY the disposable byte-test DB must not be blocked by a
      // leaked failed-open connection. No real application DB is touched here.
      await request<JSAny?>(web.window.indexedDB.deleteDatabase(name))
          .timeout(const Duration(seconds: 5));
    },
  );
}

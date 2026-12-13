part of 'batched_indexeddb.dart';

// Format of the files store: `{name: <path>, length: <size>}`. See also
// [_FileEntry], which is the actual object that we're storing in the
// database.
const _filesStore = 'files';
const _fileName = 'name';
const _fileNameIndex = 'fileName';

// Format of blocks store: Key is a (file id, offset) pair, value is a blob.
// Each blob is 4096 bytes large. If we have a file that isn't a multiple of
// this length, we set the "length" attribute on the file instead of storing
// shorter blobs. This simplifies the implementation.
const _blocksStore = 'blocks';
final _storesJs = [_filesStore.toJS, _blocksStore.toJS].toJS;

const _blockSize = 4096;
const _maxFileSize = 9007199254740992;

@JS('Blob')
external JSFunction get _blobConstructor;

/// An (asynchronous) file system implementation backed by IndexedDB.
///
/// For a synchronous variant of this that implements [FileSystem], use
/// [BatchedIndexedDbFileSystem]. It uses an in-memory cache to synchronously wrap this
/// file system (at the loss of durability guarantees).
class AsynchronousBatchedIndexedDbFileSystem {
  web.IDBDatabase? _database;
  final String _dbName;

  AsynchronousBatchedIndexedDbFileSystem(this._dbName);

  web.IDBDatabase? get database => _database;

  bool get _isClosed => _database == null;

  Future<void> open() async {
    // We need to wrap the open call in a completer. Otherwise the `open()`
    // future never completes if we're blocked.
    final completer = Completer<web.IDBDatabase>.sync();
    final openRequest = indexedDB!.open(_dbName, 1);
    openRequest.onupgradeneeded = (web.IDBVersionChangeEvent change) {
      final database = openRequest.result as web.IDBDatabase;
      if (change.oldVersion == 0) {
        final files = database.createObjectStore(
          _filesStore,
          web.IDBObjectStoreParameters(autoIncrement: true),
        );
        files.createIndex(
          _fileNameIndex,
          _fileName.toJS,
          web.IDBIndexParameters(unique: true),
        );

        database.createObjectStore(_blocksStore);
      }
    }.toJS;

    final openFuture = openRequest.completeOrBlocked<web.IDBDatabase>();
    completer.complete(openFuture);
    _database = await completer.future;
  }

  void close() {
    _database?.close();
    _database = null;
  }

  Future<void> _runTransaction(
    Future<void> Function(_IndexedDbTransaction) body, {
    required String mode,
  }) async {
    final raw = _database!.transaction(_storesJs, mode);
    final tx = _IndexedDbTransaction(raw);
    await runWithNativeMicrotasks(() async {
      try {
        await body(tx);
      } on Object {
        raw.abort();
        rethrow;
      }
      raw.commit();
    });

    await tx._completer.future;
    if (tx.closeAfterwards) {
      close();
    }
  }

  Future<void> _performWrites(List<_IndexedDbWorkItem> items) {
    return _runTransaction(mode: 'readwrite', (tx) async {
      for (final item in items) {
        await item.run(tx);
      }
    });
  }
}

final class _IndexedDbTransaction {
  final web.IDBTransaction _transaction;
  final Completer<void> _completer = Completer.sync();
  var closeAfterwards = false;

  final web.IDBObjectStore _files, _blocks;

  _IndexedDbTransaction(this._transaction)
    : _files = _transaction.objectStore(_filesStore),
      _blocks = _transaction.objectStore(_blocksStore) {
    final handleComplete = () {
      _completer.complete();
    }.toJS;

    _transaction.oncomplete = handleComplete;
    _transaction.onabort = handleComplete;
    _transaction.onerror = () {
      _completer.completeError(
        _transaction.error ?? web.DOMException('IDB transaction error'),
      );
    }.toJS;
  }

  void _checkNotClosed() {
    if (_completer.isCompleted) {
      throw StateError('IDB transaction already completed');
    }
  }

  web.IDBKeyRange _rangeOverFile(
    int fileId, {
    int startOffset = 0,
    int endOffsetInclusive = _maxFileSize,
  }) {
    // The key of blocks is an array, [fileId, offset]. So if we want to iterate
    // through a fixed file, we use `[fileId, 0]` as a lower and `[fileId, max]`
    // as a higher bound.
    return web.IDBKeyRange.bound(
      [fileId.toJS, startOffset.toJS].toJS,
      [fileId.toJS, endOffsetInclusive.toJS].toJS,
    );
  }

  Future<void> clear() {
    _checkNotClosed();

    return (_files.clear().complete(), _blocks.clear().complete()).wait;
  }

  /// Loads all file paths and their ids.
  Future<Map<String, int>> listFiles() async {
    final result = <String, int>{};

    final iterator = _files
        .index(_fileNameIndex)
        .openKeyCursor()
        .cursorIterator();

    while (await iterator.moveNext()) {
      final row = iterator.current;

      result[(row.key! as JSString).toDart] =
          (row.primaryKey! as JSNumber).toDartInt;
    }
    return result;
  }

  Future<int?> fileIdForPath(String path) async {
    final index = _files.index(_fileNameIndex);

    return (await index.getKey(path.toJS).complete<JSNumber>()).toDartInt;
  }

  Future<_FileEntry> _readFile(int fileId) {
    return _files.get(fileId.toJS).complete<_FileEntry?>().then((value) {
      if (value == null) {
        throw ArgumentError.value(
          fileId,
          'fileId',
          'File not found in database',
        );
      } else {
        return value;
      }
    });
  }

  /// Starts reading all blocks for a file.
  ///
  /// In older versions of this package, we stored binary data as [web.Blob]
  /// instances that can only be read asynchronously. We can't await that read
  /// while we have an IndexedDB transaction though, as yielding can invalidate
  /// the transaction. These reads are put into [additionalReads] and must be
  /// awaited after the transaction.
  Future<Uint8Buffer> startRead(
    int fileId,
    List<Future<void>> additionalReads,
  ) async {
    final file = await _readFile(fileId);
    final result = Uint8Buffer(file.length);

    // Same compound keys and 4096-byte payloads as sqlite3 3.8.0. Use bounded
    // pages to avoid one browser event round-trip per historical block. Both
    // requests are issued in the SAME readonly transaction and range.
    JSAny? after;
    while (true) {
      final range = after == null
          ? _rangeOverFile(fileId)
          : web.IDBKeyRange.bound(
              after,
              [fileId.toJS, _maxFileSize.toJS].toJS,
              true,
            );
      final requests = await (
        _blocks.getAllKeys(range, 256).complete<JSArray>(),
        _blocks.getAll(range, 256).complete<JSArray>(),
      ).wait;
      final keys = requests.$1.toDart;
      final values = requests.$2.toDart;
      if (keys.length != values.length) {
        throw StateError('indexeddb_read_batch_mismatch');
      }
      for (var i = 0; i < keys.length; i++) {
        final key = (keys[i] as JSArray).toDart;
        if (key.length != 2 || (key[0] as JSNumber).toDartInt != fileId) {
          throw StateError('indexeddb_read_key_mismatch');
        }
        final rowOffset = (key[1] as JSNumber).toDartInt;
        if (rowOffset < 0 || rowOffset % _blockSize != 0) {
          throw StateError('indexeddb_read_offset_invalid');
        }
        // Historical trailing blocks are ignored, matching upstream behavior.
        if (rowOffset >= file.length) continue;
        final length = min(_blockSize, file.length - rowOffset);
        void completeRead(ByteBuffer data) {
          if (data.lengthInBytes < length) {
            throw StateError('indexeddb_read_block_truncated');
          }
          result.setAll(rowOffset, data.asUint8List(0, length));
        }

        final value = values[i];
        if (value.instanceof(_blobConstructor)) {
          // Legacy Blob decoding occurs after the readonly transaction ends.
          additionalReads.add(
            (value as web.Blob).byteBuffer().then(completeRead),
          );
        } else {
          completeRead((value as JSArrayBuffer).toDart);
        }
      }
      if (keys.length < 256) break;
      after = keys.last;
    }

    return result;
  }

  Future<int> createFile(String path) async {
    _checkNotClosed();

    final res = await _files
        .put(_FileEntry(name: path, length: 0))
        .complete<JSNumber>();
    return res.toDartInt;
  }

  Future<void> write(int fileId, _FileWriteRequest writes) async {
    _checkNotClosed();

    final file = await _readFile(fileId);

    Future<void> writeBlock(int blockStart, Uint8List block) async {
      assert(block.length == _blockSize, 'Invalid block size');

      // Check if we're overriding (parts of) an existing block
      final cursor = await _blocks
          .openCursor(web.IDBKeyRange.only([fileId.toJS, blockStart.toJS].toJS))
          .complete<web.IDBCursorWithValue?>();

      final value = block.buffer.toJS;

      if (cursor == null) {
        // There isn't, let's write a new block
        await _blocks
            .put(value, [fileId.toJS, blockStart.toJS].toJS)
            .complete<JSAny?>();
      } else {
        await cursor.update(value).complete<JSAny?>();
      }
    }

    final changedOffsets = writes.replacedBlocks.keys.toList()..sort();
    await Future.wait(
      changedOffsets.map(
        (offset) => writeBlock(offset, writes.replacedBlocks[offset]!),
      ),
    );

    if (writes.newFileLength != file.length) {
      final fileCursor = _files.openCursor(fileId.toJS).cursorIterator();
      await fileCursor.moveNext();
      // Update the file length as recorded in the database
      await fileCursor.current
          .update(_FileEntry(name: file.name, length: writes.newFileLength))
          .complete();
    }
  }

  Future<void> truncate(int fileId, int length) async {
    _checkNotClosed();

    // First, let's find the size of the file
    final file = await _readFile(fileId);
    final fileLength = file.length;

    if (fileLength > length) {
      final endOffset = (length ~/ _blockSize) * _blockSize;

      // Delete all higher blocks (those starting at or past the end offset).
      await _blocks
          .delete(_rangeOverFile(fileId, startOffset: endOffset))
          .complete();
    } else if (fileLength < length) {
      // We don't need to do anything here, missing blocks count as zero bytes.
    }

    // Update the file length as recorded in the database
    final fileCursor = _files.openCursor(fileId.toJS).cursorIterator();
    await fileCursor.moveNext();

    await fileCursor.current
        .update(_FileEntry(name: file.name, length: length))
        .complete();
  }

  Future<void> deleteFile(int id) async {
    _checkNotClosed();

    final blocksRange = _rangeOverFile(
      id,
      startOffset: 0,
      endOffsetInclusive: _maxFileSize,
    );
    await Future.wait<void>([
      _blocks.delete(blocksRange).complete(),
      _files.delete(id.toJS).complete(),
    ]);
  }
}

/// An object that we store in IndexedDB to keep track of files.
///
/// Using a `@JS` is easier than dealing with JavaScript objects exported as
/// maps.
@JS()
extension type _FileEntry._(JSObject _) implements JSObject {
  external String get name;
  external int get length;

  external factory _FileEntry({required String name, required int length});
}

class _FileWriteRequest {
  final Uint8List originalContent;
  final Map<int, Uint8List> replacedBlocks = {};
  int newFileLength;

  _FileWriteRequest(this.originalContent)
    : newFileLength = originalContent.length;

  void _updateBlock(int blockOffset, int offsetInBlock, Uint8List data) {
    final block = replacedBlocks.putIfAbsent(blockOffset, () {
      final block = Uint8List(_blockSize);

      if (originalContent.length > blockOffset) {
        block.setAll(
          0,
          originalContent.buffer.asUint8List(
            originalContent.offsetInBytes + blockOffset,
            min(_blockSize, originalContent.length - blockOffset),
          ),
        );
      }

      return block;
    });

    block.setAll(offsetInBlock, data);
  }

  void addWrite(int offset, Uint8List data) {
    var offsetInData = 0;
    while (offsetInData < data.length) {
      final offsetInFile = offset + offsetInData;
      final blockStart = offsetInFile ~/ _blockSize * _blockSize;

      int offsetInBlock, bytesToWrite;

      if (offsetInFile % _blockSize != 0) {
        // Write to block boundary
        offsetInBlock = offsetInFile % _blockSize;
        bytesToWrite = min(
          _blockSize - offsetInBlock,
          data.length - offsetInData,
        );
      } else {
        // Write full block if possible
        bytesToWrite = min(_blockSize, data.length - offsetInData);
        offsetInBlock = 0;
      }

      final chunk = data.buffer.asUint8List(
        data.offsetInBytes + offsetInData,
        bytesToWrite,
      );
      offsetInData += bytesToWrite;

      _updateBlock(blockStart, offsetInBlock, chunk);
    }

    newFileLength = max(newFileLength, offset + data.length);
  }
}

class _OffsetAndBuffer {
  final int offset;
  final Uint8List buffer;

  _OffsetAndBuffer(this.offset, this.buffer);
}

/// A file system storing files divided into blocks in an IndexedDB database.
///
/// As sqlite3's file system is synchronous and IndexedDB isn't, no guarantees
/// on durability can be made. Instead, file changes are written at some point
/// after the database is changed. However you can wait for changes manually
/// with [flush].
///
/// {@category wasm}

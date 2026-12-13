part of 'batched_indexeddb.dart';

final class BatchedIndexedDbFileSystem extends BaseVirtualFileSystem {
  final AsynchronousBatchedIndexedDbFileSystem _asynchronous;

  var _isClosing = false;
  Future<void>? _currentWork;

  bool _writeAutomatically = true;

  // A cache so that synchronous changes are visible right away
  final InMemoryFileSystem _memory;
  final LinkedList<_IndexedDbWorkItem> _pendingWork = LinkedList();

  final Set<String> _inMemoryOnlyFiles = {};
  final Map<String, int> _knownFileIds = {};

  BatchedIndexedDbFileSystem._(
    String dbName, {
    String vfsName = 'indexeddb',
    super.random,
  }) : _asynchronous = AsynchronousBatchedIndexedDbFileSystem(dbName),
       _memory = InMemoryFileSystem(random: random),
       super(name: vfsName);

  /// Loads an IndexedDB file system identified by the [dbName].
  ///
  /// Each file system with a different name will store an independent file
  /// system.
  ///
  /// The [writeAutomatically] parameter controls how writes are persisted in
  /// IndexedDB. When enabled (the default), writes are asynchronously written
  /// to IndexedDB without any durability guarantees. You can invoke [flush] to
  /// force a transaction, though.
  /// When disabled, no IndexedDB writes are scheduled by default. Instead, all
  /// writes are batched up until [flush] is called explicitly. This allows
  /// being more explicit about when to write to IndexedDB.
  static Future<BatchedIndexedDbFileSystem> open({
    required String dbName,
    String vfsName = 'indexeddb',
    Random? random,
    bool writeAutomatically = true,
  }) async {
    final fs = BatchedIndexedDbFileSystem._(
      dbName,
      vfsName: vfsName,
      random: random,
    );
    fs._writeAutomatically = writeAutomatically;
    try {
      await fs._asynchronous.open();
      await fs._readFiles();
      return fs;
    } catch (_) {
      // Loading is read-only; discard the incomplete mirror and close its
      // connection without scheduling flushes/writes on failed initialization.
      fs._asynchronous.close();
      rethrow;
    }
  }

  /// Returns all IndexedDB database names accessible from the current context.
  ///
  /// This may return `null` if `IDBFactory.databases()` is not supported by the
  /// current browser.
  static Future<List<String>?> databases() async {
    return (await indexedDB!.databases().toDart).toDart
        .map((e) => e.name)
        .toList();
  }

  /// Deletes an IndexedDB database.
  static Future<void> deleteDatabase([
    String dbName = 'sqlite3_databases',
  ]) async {
    // A bug in Dart SDK can cause deadlock here. Timeout added as workaround
    // https://github.com/dart-lang/sdk/issues/48854
    await indexedDB!
        .deleteDatabase(dbName)
        .completeOrBlocked()
        .timeout(
          const Duration(milliseconds: 1000),
          onTimeout: () => throw VfsException(1),
        );
  }

  /// Whether this file system is closing or closed.
  ///
  /// To await a full close operation, call and await [close].
  bool get isClosed => _isClosing || _asynchronous._isClosed;

  Future<void> _submitWork(_IndexedDbWorkItem work) {
    _checkClosed();

    // See if this unit of work can be combined with scheduled work units.
    if (work.insertInto(_pendingWork)) {
      _startWorkingIfNeeded(isImplicit: true);
      return work.completer.future;
    } else {
      // This item determined that it doesn't need to do any work at its place
      // in the queue, so just skip it.
      return Future.value();
    }
  }

  Future<void> _submitWorkFunction(
    Future<void> Function(_IndexedDbTransaction) work,
    String description,
  ) {
    return _submitWork(_FunctionWorkItem(work, description));
  }

  Future<void> _startWorkingIfNeeded({required bool isImplicit}) async {
    if (isImplicit && !_writeAutomatically) return;

    if (_currentWork == null && _pendingWork.isNotEmpty) {
      final items = _pendingWork.toList();
      _pendingWork.clear();

      await (_currentWork = _asynchronous._performWrites(items).whenComplete(
        () {
          _currentWork = null;

          for (final item in items) {
            item.completer.complete();
          }

          // In case there's another item in the waiting list
          _startWorkingIfNeeded(isImplicit: isImplicit);
        },
      ));
    }
  }

  Future<void> close() async {
    if (!_isClosing) {
      final result = _submitWorkFunction((tx) async {
        tx.closeAfterwards = true;
      }, 'close');
      _isClosing = true;
      _startWorkingIfNeeded(isImplicit: false);
      return result;
    } else if (_pendingWork.isNotEmpty) {
      // Already closing, await all pending operations then.
      final op = _pendingWork.last;
      return op.completer.future;
    }
  }

  void _checkClosed() {
    if (isClosed) {
      throw VfsException(SqlError.SQLITE_IOERR);
    }
  }

  Future<int> _fileId(_IndexedDbTransaction tx, String path) async {
    if (_knownFileIds.containsKey(path)) {
      return _knownFileIds[path]!;
    } else {
      return _knownFileIds[path] = (await tx.fileIdForPath(path))!;
    }
  }

  Future<void> _readFiles() async {
    final additionalReads = <Future<void>>[];

    await _asynchronous._runTransaction(mode: 'readonly', (tx) async {
      final rawFiles = await tx.listFiles();
      _knownFileIds.addAll(rawFiles);

      for (final entry in rawFiles.entries) {
        final name = entry.key;
        final fileId = entry.value;

        final data = await tx.startRead(fileId, additionalReads);
        _memory.fileData[name] = data;
      }
    });
    await additionalReads.wait;
  }

  /// Waits for all pending operations to finish, then completes the future.
  ///
  /// Each call to [flush] will await pending operations made _before_ the call.
  /// Operations started after this [flush] call will not be awaited by the
  /// returned future.
  Future<void> flush() {
    return _currentWork ?? _startWorkingIfNeeded(isImplicit: false);
  }

  @override
  int xAccess(String path, int flags) => _memory.xAccess(path, flags);

  @override
  void xDelete(String path, int syncDir) {
    _memory.xDelete(path, syncDir);

    if (!_inMemoryOnlyFiles.remove(path)) {
      _submitWork(_DeleteFileWorkItem(this, path));
    }
  }

  @override
  String xFullPathName(String path) => _memory.xFullPathName(path);

  @override
  XOpenResult xOpen(Sqlite3Filename path, int flags) {
    final pathStr = path.path ?? random.randomFileName(prefix: '/');
    final existedBefore = _memory.xAccess(pathStr, 0) != 0;

    final inMemoryFile = _memory.xOpen(Sqlite3Filename(pathStr), flags);
    final deleteOnClose = (flags & SqlFlag.SQLITE_OPEN_DELETEONCLOSE) != 0;

    if (!existedBefore) {
      if (deleteOnClose) {
        // No point in persisting this file, it doesn't exist and won't exist
        // after we're done.
        _inMemoryOnlyFiles.add(pathStr);
      } else {
        _submitWork(_CreateFileWorkItem(this, pathStr));
      }
    }

    return (
      outFlags: 0,
      file: _IndexedDbFile(this, inMemoryFile.file, pathStr),
    );
  }

  @override
  void xSleep(Duration duration) {
    // noop
  }
}

class _IndexedDbFile implements VirtualFileSystemFileV1 {
  final BatchedIndexedDbFileSystem vfs;
  final VirtualFileSystemFile memoryFile;
  final String path;

  _IndexedDbFile(this.vfs, this.memoryFile, this.path);

  @override
  void xRead(Uint8List target, int fileOffset) {
    memoryFile.xRead(target, fileOffset);
  }

  @override
  int get xDeviceCharacteristics => 0;

  @override
  int get xSectorSize => 4096;

  @override
  int xCheckReservedLock() => memoryFile.xCheckReservedLock();

  @override
  void xClose() {}

  @override
  int xFileSize() => memoryFile.xFileSize();

  @override
  void xLock(int mode) => memoryFile.xLock(mode);

  @override
  void xSync(int flags) {
    // We can't wait for a sync either way, so this just has to be a noop
  }

  @override
  int xFileControl(int op, int ptr) {
    return SqlError.SQLITE_NOTFOUND;
  }

  @override
  void xTruncate(int size) {
    vfs._checkClosed();
    memoryFile.xTruncate(size);

    if (!vfs._inMemoryOnlyFiles.contains(path)) {
      vfs._submitWorkFunction(
        (tx) async => tx.truncate(await vfs._fileId(tx, path), size),
        'truncate $path',
      );
    }
  }

  @override
  void xUnlock(int mode) => memoryFile.xUnlock(mode);

  @override
  void xWrite(Uint8List buffer, int fileOffset) {
    vfs._checkClosed();

    if (vfs._inMemoryOnlyFiles.contains(path)) {
      // There's nothing to persist, so we just forward the write to the in-
      // memory buffer.
      memoryFile.xWrite(buffer, fileOffset);
      return;
    }

    final previousContent = vfs._memory.fileData[path] ?? Uint8Buffer();
    final previousList = previousContent.buffer.asUint8List(
      0,
      previousContent.length,
    );
    memoryFile.xWrite(buffer, fileOffset);

    // We need to copy the buffer for the write because it will become invalid
    // after this synchronous method returns.
    final copy = Uint8List(buffer.length)..setAll(0, buffer);

    vfs._submitWork(
      _WriteFileWorkItem(vfs, path, previousList)
        ..writes.add(_OffsetAndBuffer(fileOffset, copy)),
    );
  }
}

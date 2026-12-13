import 'dart:convert';
import 'dart:io';

import 'witness_codec.dart';
import 'witness_store.dart';

/// INACTIVE native Flutter persistence, independent FILE, no business DB.
/// OS lock is released by process death; the lock file is NEVER unlinked or
/// stolen. fsync(file)+atomic rename; directory/power-loss durability remains a
/// real-device acceptance gate (dart:io provides no portable directory fsync).
class NativeWitnessStore implements WitnessDurableStore {
  NativeWitnessStore._(this.root, this.guard);
  final String root;
  final void Function() guard;
  bool _busy = false;
  static final Set<String> _held = {};
  static Future<NativeWitnessStore> open(
    String root,
    List<String> forbiddenRoots,
    void Function() guard,
  ) async {
    guard();
    if (!root.startsWith('/') || forbiddenRoots.length < 2) witnessFail();
    final directory = Directory(root);
    if (await FileSystemEntity.type(root, followLinks: false) !=
            FileSystemEntityType.directory ||
        await directory.resolveSymbolicLinks() != root) {
      witnessFail();
    }
    guard();
    final stat = await directory.stat();
    if ((stat.mode & 0x3f) != 0) witnessFail();
    for (final path in forbiddenRoots) {
      final f = await Directory(path).resolveSymbolicLinks();
      guard();
      if (root == f || root.startsWith('$f/') || f.startsWith('$root/')) {
        witnessFail();
      }
    }
    return NativeWitnessStore._(root, guard);
  }

  Future<T> _locked<T>(Future<T> Function() work) async {
    guard();
    if (_busy || !_held.add(root)) witnessFail();
    _busy = true;
    RandomAccessFile? handle;
    var locked = false;
    try {
      final path = '$root/lock';
      final kind = await FileSystemEntity.type(path, followLinks: false);
      if (kind != FileSystemEntityType.notFound &&
          kind != FileSystemEntityType.file) {
        witnessFail();
      }
      guard();
      handle = await File(path).open(mode: FileMode.append);
      await handle.lock(FileLock.exclusive);
      locked = true;
      guard();
      return await work();
    } finally {
      if (locked) await handle?.unlock();
      await handle?.close();
      _busy = false;
      _held.remove(root);
    }
  }

  Future<Map<String, dynamic>?> _read() async {
    final file = File('$root/state.json');
    final kind = await FileSystemEntity.type(file.path, followLinks: false);
    guard();
    if (kind == FileSystemEntityType.notFound) return null;
    if (kind != FileSystemEntityType.file || await file.length() > 262144) {
      witnessFail();
    }
    final text = await file.readAsString();
    guard();
    return jsonDecode(text) as Map<String, dynamic>;
  }

  @override
  Future<Map<String, dynamic>?> read() => _locked(_read);
  @override
  Future<void> compareAndSwap(String expected, Map<String, dynamic> next) =>
      _locked(() async {
        if (witnessDigest(await _read()) != expected) witnessFail();
        final text = witnessCanonical(next);
        if (utf8.encode(text).length > 262144) witnessFail();
        final temp = File('$root/pending-${witnessRandom()}.json');
        try {
          guard();
          await temp.writeAsString(text, flush: true);
          guard();
          await temp.rename('$root/state.json');
          guard();
        } finally {
          if (await temp.exists()) await temp.delete();
        }
      });
}

import 'dart:async';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/sync/sync_cursor_scope.dart';
import 'package:app/core/sync/sync_engine.dart';
import 'package:app/core/sync/sync_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

// Empty SQLite schema and cursor/device metadata only. No business entities,
// orders, inventory, purchases, payments or accounting entries are created.
class _EmptyTransport implements SyncTransport {
  final seen = <String?>[];
  Completer<SyncPullResult>? pending;
  String next = '7';
  @override
  Future<SyncPullResult> pull({
    required String deviceId,
    required String? cursor,
  }) async {
    seen.add(cursor);
    return pending == null
        ? SyncPullResult(nextCursor: next, entities: const [])
        : pending!.future;
  }

  @override
  Future<SyncPushResult> push({
    required String deviceId,
    required LocalSyncOperation operation,
  }) => throw UnsupportedError('No outbox or business writes in this test');
}

String key({
  String authority = 'https://server.invalid/v1',
  String actor = 'account',
  String company = 'company',
}) => scopedSyncCursorKey(authority: authority, actor: actor, company: company);

void main() {
  test('cursor keys isolate account, company and authority without encoding plaintext', () {
    final original = key();
    expect(original, key());
    expect(
      {
        original,
        key(actor: 'other'),
        key(company: 'other'),
        key(authority: 'https://other.invalid/v1'),
      }.length,
      4,
    );
    expect(original.contains('account'), isFalse);
    expect(original.contains('server.invalid'), isFalse);
    expect(original, matches(RegExp(r'^sync_cursor\.v2\.[a-f0-9]{64}$')));
  });

  test('cursor boundaries cannot collide by concatenating identity text', () {
    expect(
      key(actor: 'a:b', company: 'c'),
      isNot(key(actor: 'a', company: 'b:c')),
    );
  });

  test(
    'new authority starts from zero, preserving former and legacy cursors',
    () async {
      final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      addTearDown(db.close);
      db.setSyncMetadata('sync_cursor', '999');
      final first = _EmptyTransport();
      await SyncEngine(db, first, cursorKey: key()).runOnce();
      expect(first.seen, [null]);
      expect(db.syncMetadata(key()), '7');
      final second = _EmptyTransport()..next = '3';
      final secondKey = key(company: 'other');
      await SyncEngine(db, second, cursorKey: secondKey).runOnce();
      expect(second.seen, [null]);
      expect(db.syncMetadata(secondKey), '3');
      expect(db.syncMetadata(key()), '7');
      expect(db.syncMetadata('sync_cursor'), '999');
      await SyncEngine(db, first, cursorKey: key()).runOnce();
      expect(first.seen, [null, '7']);
      expect(db.pendingSyncCount(), 0);
    },
  );

  test(
    'delayed pull from a former scope cannot advance either cursor',
    () async {
      final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      addTearDown(db.close);
      var current = true;
      final transport = _EmptyTransport()
        ..pending = Completer<SyncPullResult>();
      final run = SyncEngine(
        db,
        transport,
        cursorKey: key(),
        isCurrent: () => current,
      ).runOnce();
      await Future<void>.delayed(Duration.zero);
      expect(transport.seen, [null]);
      current = false;
      transport.pending!.complete(
        const SyncPullResult(nextCursor: '900', entities: []),
      );
      await run;
      expect(db.syncMetadata(key()), isNull);
      expect(db.syncMetadata(key(company: 'other')), isNull);
    },
  );
}

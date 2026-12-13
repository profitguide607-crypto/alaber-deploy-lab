import 'dart:convert';
import 'dart:io';

import 'package:app/core/authorization/visitor_identity.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

// Identity metadata only: no orders, sales, invoices or financial fixtures.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const key = LocalDatabase.visitorPrincipalMetadataKey;

  test(
    'fresh principals are independent, stable and not device credentials',
    () {
      final a = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      final b = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      addTearDown(a.close);
      addTearDown(b.close);
      final id = a.visitorPrincipalId();
      expect(RegExp(r'^guest:v1:[a-f0-9]{64}$').hasMatch(id), true);
      expect(id, isNot(b.visitorPrincipalId()));
      a.setSyncMetadata('device_id', 'replacement-device');
      expect(a.visitorPrincipalId(), id);
      expect(a.entityRecords('session_user'), isEmpty);
      expect(a.pendingSyncCount(), 0);
    },
  );

  for (final schemaMarker in [false, true]) {
    test('legacy device identity preserved with schema marker $schemaMarker', () {
      final raw = sqlite3.openInMemory();
      raw.execute(
        'CREATE TABLE sync_metadata(key TEXT PRIMARY KEY,value TEXT NOT NULL)',
      );
      raw.execute(
        "INSERT INTO sync_metadata VALUES('device_id','device-legacy-17')",
      );
      raw.execute(
        "INSERT INTO sync_metadata VALUES('local_session_user_id','guest:device-legacy-17')",
      );
      if (schemaMarker) {
        raw.execute(
          'CREATE TABLE local_schema_meta(key TEXT PRIMARY KEY,value TEXT NOT NULL,updated_at_ms INTEGER NOT NULL)',
        );
        raw.execute(
          "INSERT INTO local_schema_meta VALUES('schema_version','2',0)",
        );
      }
      final db = LocalDatabase.inMemoryForTest(raw);
      addTearDown(db.close);
      expect(db.visitorPrincipalId(), 'guest:device-legacy-17');
      expect(db.syncMetadata('local_session_user_id'), db.visitorPrincipalId());
      db.setSyncMetadata('device_id', 'device-new-transport');
      expect(db.visitorPrincipalId(), 'guest:device-legacy-17');
      expect(db.entityRecords('session_user'), isEmpty);
      expect(db.pendingSyncCount(), 0);
    });
  }

  test('principal survives physical SQLite close and reopen unchanged', () {
    final dir = Directory.systemTemp.createTempSync('alaber-visitor-metadata-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/identity.sqlite';
    final first = LocalDatabase.inMemoryForTest(sqlite3.open(path));
    final id = first.visitorPrincipalId();
    first.deviceId();
    first.close();
    final reopened = LocalDatabase.inMemoryForTest(sqlite3.open(path));
    addTearDown(reopened.close);
    expect(reopened.visitorPrincipalId(), id);
  });

  for (final damage in ['missing', 'corrupt', 'future_version']) {
    test('reopen refuses $damage migrated identity without replacement', () {
      final dir = Directory.systemTemp.createTempSync('alaber-identity-fault-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final path = '${dir.path}/identity.sqlite';
      final first = LocalDatabase.inMemoryForTest(sqlite3.open(path));
      first.deviceId();
      first.close();
      final damaged = sqlite3.open(path);
      if (damage == 'missing') {
        damaged.execute('DELETE FROM sync_metadata WHERE key=?', [key]);
      } else if (damage == 'corrupt') {
        damaged.execute('UPDATE sync_metadata SET value=? WHERE key=?', [
          'guest:v1:bad',
          key,
        ]);
      } else {
        damaged.execute(
          "UPDATE local_schema_meta SET value='2' WHERE key='visitor_principal_version'",
        );
      }
      addTearDown(damaged.close);
      final before = damaged
          .select('SELECT * FROM sync_metadata ORDER BY key')
          .map((r) => Map<String, Object?>.from(r))
          .toList();
      expect(() => LocalDatabase.inMemoryForTest(damaged), throwsStateError);
      final after = damaged
          .select('SELECT * FROM sync_metadata ORDER BY key')
          .map((r) => Map<String, Object?>.from(r))
          .toList();
      expect(after, before);
    });
  }

  test('metadata API refuses identity rebinding even in maintenance', () async {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    final id = db.visitorPrincipalId();
    db.setSyncMetadata(key, id);
    expect(() => db.setSyncMetadata(key, 'guest:other'), throwsStateError);
    final lease = db.beginMaintenance();
    try {
      await db.runMaintenanceWork(lease, () async {
        expect(() => db.setSyncMetadata(key, 'guest:other'), throwsStateError);
      });
    } finally {
      db.endMaintenance(lease);
    }
    expect(db.visitorPrincipalId(), id);
  });

  test(
    'missing or corrupt principal fails closed, never guesses device identity',
    () {
      final raw = sqlite3.openInMemory();
      final db = LocalDatabase.inMemoryForTest(raw);
      addTearDown(db.close);
      for (final invalid in [
        'guest:v1:bad',
        'guest:bad\nvalue',
        '',
        'user-1',
      ]) {
        raw.execute('UPDATE sync_metadata SET value=? WHERE key=?', [
          invalid,
          key,
        ]);
        expect(db.visitorPrincipalId, throwsStateError);
      }
      raw.execute('DELETE FROM sync_metadata WHERE key=?', [key]);
      expect(db.visitorPrincipalId, throwsStateError);
    },
  );

  test(
    'reset preserves visitor principal and restore-review quarantine',
    () async {
      final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      addTearDown(db.close);
      final id = db.visitorPrincipalId();
      final lease = db.beginMaintenance();
      try {
        await db.runMaintenanceWork(
          lease,
          () async => db.resetLocalBusinessData(suspendSync: true),
        );
      } finally {
        db.endMaintenance(lease);
      }
      expect(db.visitorPrincipalId(), id);
      expect(db.requiresRestoreReview, true);
    },
  );

  test(
    'JSON backup cannot transfer source visitor identity to another workspace',
    () {
      final source = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      final target = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      addTearDown(source.close);
      addTearDown(target.close);
      final sourceId = source.visitorPrincipalId();
      final targetId = target.visitorPrincipalId();
      final document = source.createLocalBackupDocument();
      expect(jsonEncode(document), isNot(contains(sourceId)));
      target.restoreLocalBackupDocument(document);
      expect(target.visitorPrincipalId(), targetId);
      expect(target.visitorPrincipalId(), isNot(sourceId));
      expect(target.requiresRestoreReview, true);
    },
  );

  test(
    'SQLite snapshot excludes visitor metadata and retains target identity',
    () async {
      final source = LocalDatabase.inMemoryForTest(
        sqlite3.open(':memory:', uri: true),
      );
      final target = LocalDatabase.inMemoryForTest(
        sqlite3.open(':memory:', uri: true),
      );
      addTearDown(source.close);
      addTearDown(target.close);
      final sourceId = source.visitorPrincipalId();
      final targetId = target.visitorPrincipalId();
      final lease = source.beginMaintenance();
      final bytes = await source.runMaintenanceWork(
        lease,
        () async => source.createSqliteBusinessSnapshot(),
      );
      source.endMaintenance(lease);
      expect(
        utf8.decode(bytes, allowMalformed: true),
        isNot(contains(sourceId)),
      );
      expect(
        utf8.decode(bytes, allowMalformed: true),
        isNot(contains('visitor_principal_version')),
      );
      final restore = target.beginMaintenance();
      try {
        await target.runMaintenanceWork(
          restore,
          () async => target.restoreSqliteBusinessSnapshot(bytes),
        );
      } finally {
        target.endMaintenance(restore);
      }
      expect(target.visitorPrincipalId(), targetId);
      expect(target.requiresRestoreReview, true);
    },
  );

  test(
    'VisitorIdentity reuses principal without creating an account or outbox',
    () {
      final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      addTearDown(db.close);
      final visitor = VisitorIdentity(LocalEntityStore(db));
      final session = visitor.session();
      expect(session.id, db.visitorPrincipalId());
      expect(session.isGuest, true);
      expect(session.isLocalOnly, true);
      expect(session.isLocalAdmin, false);
      expect(db.entityRecords('session_user'), isEmpty);
      expect(db.pendingSyncCount(), 0);
    },
  );
}

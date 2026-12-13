import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/media/private_media_crypto.dart';
import 'package:app/core/media/private_media_ledger.dart';
import 'package:app/core/media/private_media_vault.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

class TestKeys implements PrivateMediaKeySource {
  final seed = Uint8List.fromList(List.generate(32, (i) => i + 1));
  Completer<void>? delay, entered;
  bool missing = false;
  @override
  Future<Uint8List> load(PrivateMediaScope scope) async {
    entered?.complete();
    await delay?.future;
    if (missing) throw StateError('private_media_key_unavailable');
    return Uint8List.fromList(seed);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database raw;
  late LocalDatabase db;
  late TestKeys keys;
  late PrivateMediaScope scope;
  late PrivateMediaVault vault;
  late bool current;
  final source = Uint8List.fromList(
    utf8.encode(
      'Original private bytes, not a remote URL or a public attachment.',
    ),
  );
  Future<PrivateMediaReview> prepare() => vault.prepare(
    source,
    fileName: 'owner-private.png',
    mime: 'image/png',
    purpose: 'logo',
  );
  List<Map<String, Object?>> rows() => raw
      .select(
        "SELECT * FROM entity_records WHERE entity_type LIKE 'private_media_%' ORDER BY entity_type,entity_id",
      )
      .toList();
  setUp(() {
    raw = sqlite3.openInMemory();
    db = LocalDatabase.inMemoryForTest(raw);
    keys = TestKeys();
    scope = PrivateMediaScope('workspace-1', 'owner-1', 'company-1');
    current = true;
    vault = PrivateMediaVault(
      database: db,
      scope: scope,
      keys: keys,
      isCurrent: () => current,
    );
  });
  tearDown(() => db.close());
  test('preparation encrypts locally but writes no bytes/audit/receipt and has no network API', () async {
    await prepare();
    expect(rows(), isEmpty);
    expect(db.pendingSyncCount(), 0);
  });
  test('exact byte transfer, authenticated private read and durable local completion receipt are separately proven', () async {
    final review = await prepare(),
        receipt = await vault.commit(review, approved: true);
    expect(receipt['stored'], true);
    expect(receipt['network_sent'], false);
    expect(receipt['scope'], scope.digest);
    final stored = rows();
    expect(stored.length, 3);
    final serialized = jsonEncode(stored);
    expect(serialized.contains('owner-private.png'), false);
    expect(serialized.contains(base64Encode(source)), false);
    expect(serialized.contains(utf8.decode(source)), false);
    final result = await vault.read(review.operation);
    expect(result.bytes, source);
    expect(result.metadata['name'], 'owner-private.png');
    expect(result.metadata['sha256'], privateMediaBytesHash(source));
    expect(db.pendingSyncCount(), 0);
    final reopened = PrivateMediaVault(
      database: db,
      scope: scope,
      keys: keys,
      isCurrent: () => current,
    );
    expect((await reopened.read(review.operation)).bytes, source);
  });
  test('identical bytes use distinct nonce/ciphertext, not convergent public-content encryption', () async {
    final a = await prepare();
    await vault.commit(a, approved: true);
    final b = await prepare();
    await vault.commit(b, approved: true);
    final objects = db
        .entityRecords(privateMediaObjectType)
        .map((r) => jsonDecode(r['payload_json'] as String)['box'])
        .toList();
    expect(objects[0]['nonce'], isNot(objects[1]['nonce']));
    expect(objects[0]['ciphertext'], isNot(objects[1]['ciphertext']));
    expect((await vault.read(a.operation)).bytes, source);
  });
  test('false approval is not a completion receipt', () async {
    final r = await prepare();
    await expectLater(
      Future.sync(() => vault.commit(r, approved: false)),
      throwsStateError,
    );
    expect(rows(), isEmpty);
  });
  test('same review cannot be committed twice', () async {
    final r = await prepare();
    await vault.commit(r, approved: true);
    final before = rows();
    await expectLater(
      Future.sync(() => vault.commit(r, approved: true)),
      throwsStateError,
    );
    expect(rows(), before);
  });
  test('older prepared review fails after a later accepted head, preserving later data', () async {
    final a = await prepare(), b = await prepare();
    await vault.commit(b, approved: true);
    final before = rows();
    await expectLater(
      Future.sync(() => vault.commit(a, approved: true)),
      throwsStateError,
    );
    expect(rows(), before);
    expect((await vault.read(b.operation)).bytes, source);
  });
  test('review cannot be transplanted to another vault instance', () async {
    final r = await prepare(),
        other = PrivateMediaVault(
          database: db,
          scope: scope,
          keys: keys,
          isCurrent: () => true,
        );
    await expectLater(
      Future.sync(() => other.commit(r, approved: true)),
      throwsStateError,
    );
    expect(rows(), isEmpty);
  });
  for (final field in ['workspace', 'principal', 'company']) {
    test(
      'private read rejects foreign $field even when test key bytes are identical',
      () async {
        final r = await prepare();
        await vault.commit(r, approved: true);
        final foreign = PrivateMediaScope(
          field == 'workspace' ? 'other' : 'workspace-1',
          field == 'principal' ? 'other' : 'owner-1',
          field == 'company' ? 'other' : 'company-1',
        );
        final other = PrivateMediaVault(
          database: db,
          scope: foreign,
          keys: keys,
          isCurrent: () => true,
        );
        await expectLater(
          Future.sync(() => other.read(r.operation)),
          throwsStateError,
        );
        expect((await vault.read(r.operation)).bytes, source);
      },
    );
  }
  for (final stage in ['prepare', 'commit', 'read']) {
    test(
      'missing key at $stage fails closed without auto-creation or plaintext fallback',
      () async {
        PrivateMediaReview? r;
        if (stage != 'prepare') r = await prepare();
        if (stage == 'read') await vault.commit(r!, approved: true);
        final before = rows();
        keys.missing = true;
        await expectLater(
          Future.sync(
            () => stage == 'prepare'
                ? prepare()
                : stage == 'commit'
                ? vault.commit(r!, approved: true)
                : vault.read(r!.operation),
          ),
          throwsStateError,
        );
        expect(rows(), before);
      },
    );
  }
  for (final type in [
    privateMediaObjectType,
    privateMediaReceiptType,
    privateMediaAuditType,
  ]) {
    test(
      'SQLite failure writing $type rolls bytes, receipt and audit back together',
      () async {
        final r = await prepare();
        raw.execute(
          "CREATE TEMP TRIGGER reject_media BEFORE INSERT ON entity_records WHEN NEW.entity_type='$type' BEGIN SELECT RAISE(ABORT,'injected local write failure'); END",
        );
        await expectLater(
          Future.sync(() => vault.commit(r, approved: true)),
          throwsA(anything),
        );
        expect(rows(), isEmpty);
        expect(db.pendingSyncCount(), 0);
      },
    );
    test(
      'missing $type is not silently treated as a completed object',
      () async {
        final r = await prepare();
        await vault.commit(r, approved: true);
        raw.execute('DELETE FROM entity_records WHERE entity_type=?', [type]);
        await expectLater(
          Future.sync(() => vault.read(r.operation)),
          throwsStateError,
        );
      },
    );
    test(
      'tampered $type content fails evidence checks before plaintext is returned',
      () async {
        final r = await prepare();
        await vault.commit(r, approved: true);
        final record = db.entityRecords(type).single;
        final value = Map<String, dynamic>.from(
          jsonDecode(record['payload_json'] as String),
        );
        value['unexpected'] = 'tampered';
        raw.execute(
          'UPDATE entity_records SET payload_json=? WHERE entity_type=?',
          [jsonEncode(value), type],
        );
        await expectLater(
          Future.sync(() => vault.read(r.operation)),
          throwsStateError,
        );
      },
    );
  }
  for (final stage in ['prepare', 'commit', 'read']) {
    test(
      'scope change during $stage secure-key await does not return bytes or persist stale evidence',
      () async {
        PrivateMediaReview? r;
        if (stage != 'prepare') r = await prepare();
        if (stage == 'read') await vault.commit(r!, approved: true);
        final before = rows();
        keys.entered = Completer<void>();
        keys.delay = Completer<void>();
        final operation = Future.sync(
          () => stage == 'prepare'
              ? prepare()
              : stage == 'commit'
              ? vault.commit(r!, approved: true)
              : vault.read(r!.operation),
        );
        final rejected = expectLater(operation, throwsA(anything));
        await keys.entered!.future;
        current = false;
        keys.delay!.complete();
        await rejected;
        expect(rows(), before);
      },
    );
  }
  test('restored workspace cannot activate a write or private read by reusing an older receipt', () async {
    final r = await prepare();
    await vault.commit(r, approved: true);
    db.setSyncMetadata('restore_review_required', 'yes');
    await expectLater(
      Future.sync(() => vault.read(r.operation)),
      throwsStateError,
    );
    await expectLater(Future.sync(() => prepare()), throwsStateError);
    expect(rows().length, 3);
  });
  for (final bytes in [0, privateMediaMaxBytes + 1]) {
    test(
      'size $bytes is rejected before key loading and disk writes',
      () async {
        await expectLater(
          Future.sync(
            () => vault.prepare(
              Uint8List(bytes),
              fileName: 'x',
              mime: 'application/octet-stream',
              purpose: 'file',
            ),
          ),
          throwsStateError,
        );
        expect(rows(), isEmpty);
      },
    );
  }
  for (final name in ['../secret', 'a/b', 'a\\b', 'x\u0000y', '']) {
    test(
      'private metadata rejects unsafe name without storing plaintext',
      () async {
        await expectLater(
          Future.sync(
            () => vault.prepare(
              source,
              fileName: name,
              mime: 'application/octet-stream',
              purpose: 'file',
            ),
          ),
          throwsStateError,
        );
        expect(rows(), isEmpty);
      },
    );
  }
  test('file bytes are snapshotted before the first await and never mutate caller-owned buffers', () async {
    final bytes = Uint8List.fromList(source),
        r = vault.prepare(
          bytes,
          fileName: 'file',
          mime: 'application/octet-stream',
          purpose: 'file',
        );
    bytes.fillRange(0, bytes.length, 99);
    final review = await r;
    await vault.commit(review, approved: true);
    expect((await vault.read(review.operation)).bytes, source);
    expect(bytes.every((v) => v == 99), true);
  });
  test('wrong secure key cannot authenticate completion evidence', () async {
    final r = await prepare();
    await vault.commit(r, approved: true);
    keys.seed[0] ^= 255;
    await expectLater(
      Future.sync(() => vault.read(r.operation)),
      throwsStateError,
    );
  });
  test(
    'four MiB upper-bound file is stored encrypted and read back byte-for-byte',
    () async {
      final bytes = Uint8List(privateMediaMaxBytes);
      for (var i = 0; i < bytes.length; i++) {
        bytes[i] = i % 251;
      }
      final r = await vault.prepare(
        bytes,
        fileName: 'bounded-file',
        mime: 'application/octet-stream',
        purpose: 'file',
      );
      await vault.commit(r, approved: true);
      final result = await vault.read(r.operation);
      expect(result.bytes.length, bytes.length);
      expect(privateMediaBytesHash(result.bytes), privateMediaBytesHash(bytes));
    },
  );
  test('cipher bytes and completion evidence survive closing and reopening an isolated real SQLite file', () async {
    final directory = await Directory.systemTemp.createTemp(
      'private-media-isolated-test-',
    );
    LocalDatabase? disk;
    try {
      final path = '${directory.path}/candidate.sqlite';
      disk = LocalDatabase.inMemoryForTest(sqlite3.open(path));
      var v = PrivateMediaVault(
        database: disk,
        scope: scope,
        keys: keys,
        isCurrent: () => true,
      );
      final r = await v.prepare(
        source,
        fileName: 'local-private-file',
        mime: 'application/octet-stream',
        purpose: 'file',
      );
      await v.commit(r, approved: true);
      disk.close();
      disk = null;
      final file = await File(path).readAsBytes();
      expect(
        utf8.decode(file, allowMalformed: true).contains('local-private-file'),
        false,
      );
      expect(
        utf8.decode(file, allowMalformed: true).contains(utf8.decode(source)),
        false,
      );
      disk = LocalDatabase.inMemoryForTest(sqlite3.open(path));
      v = PrivateMediaVault(
        database: disk,
        scope: scope,
        keys: keys,
        isCurrent: () => true,
      );
      expect((await v.read(r.operation)).bytes, source);
      expect(disk.entityRecords(privateMediaReceiptType).length, 1);
    } finally {
      disk?.close();
      await directory.delete(recursive: true);
    }
  });
  test('DIAGNOSTIC ONLY: complete attacker SQLite rollback has no independent durable key-store anchor yet', () async {
    final old = await prepare(), newer = await prepare();
    await vault.commit(newer, approved: true);
    raw.execute(
      "DELETE FROM entity_records WHERE entity_type LIKE 'private_media_%'",
    );
    // Ordinary restore APIs set restore_review_required and are already denied.
    // This deliberately bypasses those APIs to document a production blocker.
    final result = await vault.commit(old, approved: true);
    expect(result['stored'], true);
    expect(PrivateMediaLedger(db).history(scope.digest, keys.seed).length, 1);
    // Passing diagnostic != anti-rollback acceptance. Keep candidate INACTIVE.
  });
}

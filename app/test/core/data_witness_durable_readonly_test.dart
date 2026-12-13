import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/core/data_witness/witness_codec.dart';
import 'package:app/core/data_witness/witness_key_ring.dart';
import 'package:app/core/data_witness/witness_local_audit.dart';
import 'package:app/core/data_witness/witness_store_native.dart';

import 'data_witness_durable_support.dart';

void main() {
  test('2 real Flutter persistent encrypted envelope interoperates with existing Node witness and survives reopen', () async {
    final f = await DurableFixture.open();
    addTearDown(f.close);
    final c = await f.client(), prepared = await c.prepare(record);
    expect(await File('${f.root.path}/client/state.json').exists(), false);
    await c.save(prepared, approved: true);
    final raw = await File('${f.root.path}/client/state.json').readAsString();
    expect(raw.contains('بيانات خاصة'), false);
    expect(raw.contains('payload'), false);
    final reopened = await f.client();
    expect(await reopened.read(), record);
    final saved = await (await f.store()).read();
    expect((saved?['events'] as List).map((e) => e['action']).toList(), [
      'stage',
      'finalize',
    ]);
    expect(f.requests.where((p) => p == 'data-witness-commit-v1').length, 1);
  });
  test('2 owner rejection performs no local or remote mutation', () async {
    final f = await DurableFixture.open();
    addTearDown(f.close);
    final c = await f.client(), p = await c.prepare(record);
    await expectLater(c.save(p, approved: false), throwsStateError);
    expect(await File('${f.root.path}/client/state.json').exists(), false);
    expect(f.requests.where((p) => p == 'data-witness-commit-v1'), isEmpty);
  });
  test(
    '2 sealed approval is one-use and changed review fails before staging',
    () async {
      final f = await DurableFixture.open();
      addTearDown(f.close);
      final c = await f.client(), p = await c.prepare(record);
      final changed = witnessCopy(p);
      changed['intent']['next_head'] = witnessRandom();
      await expectLater(c.save(changed, approved: true), throwsStateError);
      await c.save(p, approved: true);
      await expectLater(c.save(p, approved: true), throwsStateError);
      expect(await c.read(), record);
    },
  );
  test('2 complete local rollback is rejected by independently retained server head', () async {
    final f = await DurableFixture.open();
    addTearDown(f.close);
    final c = await f.client();
    await c.save(await c.prepare(record), approved: true);
    final path = File('${f.root.path}/client/state.json'),
        first = await path.readAsBytes();
    await c.save(
      await c.prepare({
        'kind': 'data',
        'payload': {'revision': 2},
      }),
      approved: true,
    );
    await path.writeAsBytes(first, flush: true);
    await expectLater((await f.client()).read(), throwsStateError);
    await expectLater((await f.client()).prepare(record), throwsStateError);
  });
  test('3 lost commit reply recovers from real durable pending by STATUS only after reopen', () async {
    final f = await DurableFixture.open();
    addTearDown(f.close);
    final c = await f.client(), p = await c.prepare(record);
    f.loseCommitReply = true;
    await expectLater(c.save(p, approved: true), throwsStateError);
    expect((await (await f.store()).read())?['pending'], isNotNull);
    f.loseCommitReply = false;
    final reopened = await f.client();
    expect(await reopened.recover(), 'recovered');
    expect(await reopened.read(), record);
    expect(f.requests.where((p) => p == 'data-witness-commit-v1').length, 1);
    expect(await reopened.recover(), 'no_pending');
  });
  test('3 uncommitted pending requires fresh decision; abandon never repeats old approval', () async {
    final f = await DurableFixture.open();
    addTearDown(f.close);
    final c = await f.client(), p = await c.prepare(record);
    f.failBeforeCommit = true;
    await expectLater(c.save(p, approved: true), throwsStateError);
    f.failBeforeCommit = false;
    final reopened = await f.client();
    expect(await reopened.recover(), 'fresh_owner_approval_required');
    await expectLater(reopened.read(), throwsStateError);
    await expectLater(
      reopened.abandonUncommitted(ownerApproved: false),
      throwsStateError,
    );
    // A not-found reply cannot cancel an in-flight COMMIT while base is live.
    await expectLater(
      reopened.abandonUncommitted(ownerApproved: true),
      throwsStateError,
    );
    final wait =
        (p['base']['expires_at'] as int) -
        DateTime.now().millisecondsSinceEpoch +
        100;
    if (wait > 0) await Future<void>.delayed(Duration(milliseconds: wait));
    await reopened.abandonUncommitted(ownerApproved: true);
    await expectLater(reopened.save(p, approved: true), throwsStateError);
    await reopened.save(await reopened.prepare(record), approved: true);
    expect(await reopened.read(), record);
  }, timeout: const Timeout(Duration(seconds: 65)));
  for (final field in [
    'audit',
    'pending',
    'local',
    'scope',
    'epoch',
    'device',
  ]) {
    test('2 stored $field tamper is rejected without remote commit', () async {
      final f = await DurableFixture.open();
      addTearDown(f.close);
      final c = await f.client();
      await c.save(await c.prepare(record), approved: true);
      final path = File('${f.root.path}/client/state.json'),
          v = jsonDecode(await path.readAsString()) as Map<String, dynamic>;
      v[field] = 'tampered';
      await path.writeAsString(jsonEncode(v), flush: true);
      final before = f.requests.length;
      await expectLater((await f.client()).read(), throwsStateError);
      expect(f.requests.length, before);
    });
  }
  for (final name in ['media', 'attachment', 'file', 'bytes']) {
    test(
      '2 rejects $name in data-only payload before witness access',
      () async {
        final f = await DurableFixture.open();
        addTearDown(f.close);
        final c = await f.client();
        await expectLater(
          c.prepare({
            'kind': 'data',
            'payload': {name: 'forbidden'},
          }),
          throwsStateError,
        );
        expect(f.requests, isEmpty);
      },
    );
  }
  test('2 invalid guard before first await forbids disk and network', () async {
    final f = await DurableFixture.open();
    addTearDown(f.close);
    final c = await f.client();
    f.current = false;
    await expectLater(c.prepare(record), throwsStateError);
    expect(f.requests, isEmpty);
  });
  test('2 context change during request prevents durable staging', () async {
    final f = await DurableFixture.open();
    addTearDown(f.close);
    final c = await f.client();
    f.changeAfterRequest = true;
    await expectLater(c.prepare(record), throwsStateError);
    expect(await File('${f.root.path}/client/state.json').exists(), false);
  });
  test(
    '6 forged server response rejected before encryption persistence',
    () async {
      final f = await DurableFixture.open();
      addTearDown(f.close);
      final c = await f.client();
      f.corruptResponse = true;
      await expectLater(c.prepare(record), throwsStateError);
      expect(await File('${f.root.path}/client/state.json').exists(), false);
    },
  );
  test('2 local CAS conflict retains original envelope and audit', () async {
    final f = await DurableFixture.open();
    addTearDown(f.close);
    final store = await f.store();
    await store.compareAndSwap(witnessDigest(null), {
      'cipher': 'first',
      'audit': 'first',
    });
    await expectLater(
      store.compareAndSwap(witnessDigest(null), {'cipher': 'second'}),
      throwsStateError,
    );
    expect(await store.read(), {'cipher': 'first', 'audit': 'first'});
  });
  for (final role in WitnessKeyRing.roles) {
    test(
      '5 client key slot $role substitution rejected against trusted enrollment pins',
      () async {
        final f = await DurableFixture.open();
        addTearDown(f.close);
        final v = witnessCopy(
          Map<String, dynamic>.from(f.info['envelope'] as Map),
        );
        v['roles'][role] = witnessB64(List.filled(32, 9));
        await expectLater(
          WitnessKeyRing.fromEnvelope(
            v,
            scope: f.info['scope'] as String,
            pins: Map<String, String>.from(f.info['pins'] as Map),
            forbiddenFingerprints: Set<String>.from(
              f.info['forbidden'] as List,
            ),
          ),
          throwsStateError,
        );
      },
    );
  }
  test(
    '5 duplicate root material is rejected even if pins are changed',
    () async {
      final f = await DurableFixture.open();
      addTearDown(f.close);
      final v = witnessCopy(
            Map<String, dynamic>.from(f.info['envelope'] as Map),
          ),
          pins = Map<String, String>.from(f.info['pins'] as Map);
      v['roles']['client-audit'] = v['roles']['client-data'];
      pins['client-audit'] = pins['client-data']!;
      await expectLater(
        WitnessKeyRing.fromEnvelope(
          v,
          scope: f.info['scope'] as String,
          pins: pins,
          forbiddenFingerprints: Set<String>.from(f.info['forbidden'] as List),
        ),
        throwsStateError,
      );
    },
  );
  test(
    '4 native client storage rejects overlap with protected roots',
    () async {
      final f = await DurableFixture.open();
      addTearDown(f.close);
      await expectLater(
        NativeWitnessStore.open('${f.root.path}/client', [
          '${f.root.path}/client',
          '${f.root.path}/chat',
        ], f.guard),
        throwsStateError,
      );
    },
  );
  test(
    '4 native client storage rejects root alias and symlink state',
    () async {
      final f = await DurableFixture.open();
      addTearDown(f.close);
      await Link('${f.root.path}/alias').create('${f.root.path}/client');
      await expectLater(
        NativeWitnessStore.open('${f.root.path}/alias', [
          '${f.root.path}/accounting',
          '${f.root.path}/chat',
        ], f.guard),
        throwsStateError,
      );
      await File('${f.root.path}/outside').writeAsString('{}');
      await Link('${f.root.path}/client/state.json')
          .create('${f.root.path}/outside');
      await expectLater((await f.store()).read(), throwsStateError);
    },
  );
  test('3 native persistent lock refuses live owner and recovers after SIGKILL without deleting lock', () async {
    final f = await DurableFixture.open();
    addTearDown(f.close);
    final child = await Process.start('dart', [
      'test/core/fixtures/data_witness_lock_worker.dart',
      '${f.root.path}/client/lock',
    ]);
    final line = await child.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .first;
    expect(line, 'LOCKED');
    await expectLater(
      (await f.store()).read(),
      throwsA(isA<FileSystemException>()),
    );
    child.kill(ProcessSignal.sigkill);
    await child.exitCode;
    final store = await f.store();
    await store.compareAndSwap(witnessDigest(null), {'cipher': 'recovered'});
    expect(await store.read(), {'cipher': 'recovered'});
    expect(await File('${f.root.path}/client/lock').exists(), true);
  });
  test(
    '5 trusted foreign-root fingerprints prohibit client key reuse',
    () async {
      final f = await DurableFixture.open();
      addTearDown(f.close);
      final pins = Map<String, String>.from(f.info['pins'] as Map);
      await expectLater(
        WitnessKeyRing.fromEnvelope(
          Map<String, dynamic>.from(f.info['envelope'] as Map),
          scope: f.info['scope'] as String,
          pins: pins,
          forbiddenFingerprints: {pins['client-data']!, pins['client-audit']!},
        ),
        throwsStateError,
      );
    },
  );
  test(
    '2 oversized JSON and unsafe numeric values rejected before any request',
    () async {
      final f = await DurableFixture.open();
      addTearDown(f.close);
      final c = await f.client();
      await expectLater(
        c.prepare({
          'kind': 'data',
          'payload': {'note': List.filled(17000, 'x').join()},
        }),
        throwsStateError,
      );
      await expectLater(
        c.prepare({
          'kind': 'data',
          'payload': {'amount': 1.5},
        }),
        throwsStateError,
      );
      expect(f.requests, isEmpty);
    },
  );
  test('2 audit append failure rolls back entire local envelope before remote commitment', () async {
    final f = await DurableFixture.open();
    addTearDown(f.close);
    final c = await f.client();
    await c.save(await c.prepare(record), approved: true);
    final file = File('${f.root.path}/client/state.json'),
        v = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    var events = List<dynamic>.from(v['events'] as List);
    while (events.length < witnessAuditLimit) {
      events = appendWitnessAudit(events, 'finalize', witnessRandom());
    }
    v['events'] = events;
    v.remove('audit');
    v['audit'] = witnessMac(f.keys.audit, v);
    await file.writeAsString(witnessCanonical(v), flush: true);
    final original = await file.readAsBytes(),
        before = f.requests.where((p) => p == 'data-witness-commit-v1').length;
    final prepared = await c.prepare(record);
    await expectLater(c.save(prepared, approved: true), throwsStateError);
    expect(await file.readAsBytes(), original);
    expect(
      f.requests.where((p) => p == 'data-witness-commit-v1').length,
      before,
    );
    expect((await (await f.store()).read())?['pending'], isNull);
  });
}

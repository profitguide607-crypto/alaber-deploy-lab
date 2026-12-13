import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:app/core/data_witness/witness_client.dart';
import 'package:app/core/data_witness/witness_codec.dart';
import 'package:app/core/data_witness/witness_key_ring.dart';
import 'package:app/core/data_witness/witness_store_native.dart';

// TEST ONLY: real isolated WitnessService over stdin, no network/port/new API.
// Test keys pass directly via private subprocess pipes, never persisted/logged.
class DurableFixture {
  DurableFixture._(this.process, this.lines, this.info, this.root, this.keys);
  final Process process;
  final StreamIterator<String> lines;
  final Map<String, dynamic> info;
  final Directory root;
  final WitnessKeyRing keys;
  final requests = <String>[];
  bool current = true, failBeforeCommit = false, loseCommitReply = false;
  bool changeAfterRequest = false, corruptResponse = false;
  void guard() {
    if (!current) throw StateError('repository_context_changed');
  }

  static Future<DurableFixture> open() async {
    final server = Directory('../server').absolute.path;
    final p = await Process.start('node', [
      '--import',
      'tsx',
      'test/fixtures/data-witness-dart-bridge.mjs',
    ], workingDirectory: server);
    // Never print bridge stdout: it contains ephemeral fixture keys.
    final lines = StreamIterator(
      p.stdout.transform(utf8.decoder).transform(const LineSplitter()),
    );
    if (!await lines.moveNext()) throw StateError('test_bridge_unavailable');
    final info = jsonDecode(lines.current) as Map<String, dynamic>;
    final root = await Directory.systemTemp.createTemp(
      'durable-witness-data-only-',
    );
    for (final n in ['client', 'accounting', 'chat']) {
      await Directory('${root.path}/$n').create();
    }
    await Process.run('chmod', [
      '700',
      root.path,
      '${root.path}/client',
      '${root.path}/accounting',
      '${root.path}/chat',
    ]);
    final keys = await WitnessKeyRing.fromEnvelope(
      Map<String, dynamic>.from(info['envelope'] as Map),
      scope: info['scope'] as String,
      pins: Map<String, String>.from(info['pins'] as Map),
      forbiddenFingerprints: Set<String>.from(info['forbidden'] as List),
    );
    return DurableFixture._(p, lines, info, root, keys);
  }

  Future<Map<String, dynamic>> send(Map<String, dynamic> frame) async {
    final protocol = frame['protocol'] as String;
    requests.add(protocol);
    if (failBeforeCommit && protocol == 'data-witness-commit-v1') {
      throw StateError('test_before_remote');
    }
    process.stdin.writeln(jsonEncode(frame));
    await process.stdin.flush();
    if (!await lines.moveNext()) throw StateError('test_bridge_closed');
    final wire = jsonDecode(lines.current) as Map<String, dynamic>;
    if (wire['ok'] is! Map) throw StateError('test_bridge_rejected');
    final r = Map<String, dynamic>.from(wire['ok'] as Map);
    if (loseCommitReply && protocol == 'data-witness-commit-v1') {
      throw StateError('test_reply_lost');
    }
    if (changeAfterRequest) current = false;
    if (corruptResponse) r['signature'] = List.filled(86, 'a').join();
    return r;
  }

  Future<NativeWitnessStore> store() => NativeWitnessStore.open(
    '${root.path}/client',
    ['${root.path}/accounting', '${root.path}/chat'],
    guard,
  );
  Future<DurableWitnessClient> client() async => DurableWitnessClient(
    store: await store(),
    keys: keys,
    scope: info['scope'] as String,
    device: info['device'] as String,
    epoch: info['epoch'] as String,
    serverPublic: witnessDecode(info['serverPublic'] as String),
    serverKeyId: info['serverKeyId'] as String,
    send: send,
    guard: guard,
  );
  Future<void> close() async {
    await process.stdin.close();
    await process.exitCode.timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        process.kill(ProcessSignal.sigkill);
        return -1;
      },
    );
    await lines.cancel();
    await root.delete(recursive: true);
  }
}

const record = <String, dynamic>{
  'kind': 'data',
  'payload': {'note': 'بيانات خاصة أصلية', 'revision': 1},
};

import 'dart:convert';

import 'package:app/core/data_witness/witness_codec.dart';
import 'package:app/core/data_witness/witness_key_ring.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'data_witness_durable_support.dart';

class KeyProbe extends FlutterSecureStorage {
  KeyProbe(this.value);
  final String? value;
  final readKeys = <String>[];
  int writes = 0;
  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    writes++;
    throw StateError('unexpected_key_write');
  }

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    readKeys.add(key);
    return value;
  }
}

void main() {
  test('5 secure client key path is exact, purpose scoped, read only and no fallback', () async {
    final f = await DurableFixture.open();
    addTearDown(f.close);
    final storage = KeyProbe(jsonEncode(f.info['envelope']));
    final keys = await WitnessKeyRing.load(
      scope: f.info['scope'] as String,
      pins: Map<String, String>.from(f.info['pins'] as Map),
      forbiddenFingerprints: Set<String>.from(f.info['forbidden'] as List),
      storage: storage,
    );
    expect(keys.scope, f.info['scope']);
    expect(storage.readKeys, [
      'alaber.data_witness.keys.v1.${f.info['scope']}',
    ]);
    expect(storage.writes, 0);
  });
  test(
    '5 missing secure key does not create, rotate or try accounting/chat slots',
    () async {
      final f = await DurableFixture.open();
      addTearDown(f.close);
      final storage = KeyProbe(null);
      await expectLater(
        WitnessKeyRing.load(
          scope: f.info['scope'] as String,
          pins: Map<String, String>.from(f.info['pins'] as Map),
          forbiddenFingerprints: Set<String>.from(f.info['forbidden'] as List),
          storage: storage,
        ),
        throwsStateError,
      );
      expect(storage.readKeys.length, 1);
      expect(storage.writes, 0);
    },
  );
  test(
    '5 wrong scope and altered role names cannot import another key envelope',
    () async {
      final f = await DurableFixture.open();
      addTearDown(f.close);
      for (final mode in ['scope', 'role']) {
        final v = witnessCopy(
          Map<String, dynamic>.from(f.info['envelope'] as Map),
        );
        if (mode == 'scope') v['scope'] = witnessRandom();
        if (mode == 'role') {
          v['roles']['chat-key'] = v['roles'].remove('client-data');
        }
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
      }
    },
  );
}

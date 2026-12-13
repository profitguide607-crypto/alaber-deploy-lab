// Tests the real Dart MethodChannel codec against isolated public vectors.
// This does NOT exercise AndroidKeyStore, a sensor, or a native OS prompt.
import 'dart:convert';

import 'package:app/core/session/device_identity_keys.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'device_identity_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const keys = NativeIdentityDeviceKeys();
  final keyId = 'a' * 64;
  final publicKey = publicVector(BigInt.from(11));
  String challenge(String nonce) => jsonEncode({
    'protocol': 'device-identity-challenge-v1',
    'key_id': keyId,
    'account': 'local-account:${'b' * 64}',
    'action': 'login',
    'revision': 1,
    'nonce': nonce * 64,
    'expires_at': DateTime.now().millisecondsSinceEpoch + 60000,
  });
  final message = challenge('0');
  final freshMessage = challenge('1');
  final otherMessage = challenge('2');
  late List<MethodCall> calls;
  late Future<Object?> Function(MethodCall) reply;

  Map<String, Object?> creation() => {
    'keyId': keyId,
    'publicKey': publicKey,
    'privateKeyExported': false,
    'userAuthenticationRequired': true,
    'hardwareBacked': true,
  };
  Map<String, Object?> proof(String text) => {
    'keyId': keyId,
    'publicKey': publicKey,
    'signature': signVector(BigInt.from(11), text),
  };
  Matcher stateCode(String code) =>
      throwsA(isA<StateError>().having((e) => e.message, 'safe code', code));
  Matcher platformCode(String code) => throwsA(
    isA<PlatformException>().having((e) => e.code, 'native category', code),
  );
  setUp(() {
    calls = [];
    reply = (call) async => call.method == 'create' ? creation() : null;
    messenger.setMockMethodCallHandler(NativeIdentityDeviceKeys.channel, (
      call,
    ) async {
      calls.add(call);
      return reply(call);
    });
  });
  tearDown(
    () => messenger.setMockMethodCallHandler(
      NativeIdentityDeviceKeys.channel,
      null,
    ),
  );

  test(
    'creation requires the full hardware and user-verification contract',
    () async {
      final key = await keys.create(keyId);
      expect(key.id, keyId);
      expect(key.publicKey, publicKey);
      expect(key.hardwareBacked, isTrue);
      expect(key.kind, 'native-hardware');
      expect(key.supportedUserVerification, isTrue);
      expect(calls.map((c) => c.method), ['create']);
      expect(calls.single.arguments, {'keyId': keyId});
    },
  );

  final invalidMetadata = <String, Object?>{
    'keyId': 'b' * 64,
    'privateKeyExported': true,
    'userAuthenticationRequired': false,
    'hardwareBacked': false,
    'publicKey': 42,
  };
  for (final entry in invalidMetadata.entries) {
    test(
      'invalid creation ${entry.key} is denied and cleans only the candidate',
      () async {
        reply = (call) async => call.method == 'create'
            ? {...creation(), entry.key: entry.value}
            : null;
        await expectLater(
          keys.create(keyId),
          stateCode('device_identity_hardware_required'),
        );
        expect(calls.map((c) => c.method), ['create', 'delete']);
        expect(calls.last.arguments, {'keyId': keyId});
      },
    );
  }
  test('null creation cannot become an accepted key', () async {
    reply = (_) async => null;
    await expectLater(
      keys.create(keyId),
      stateCode('device_identity_hardware_required'),
    );
    expect(calls.map((c) => c.method), ['create', 'delete']);
    expect(calls.last.arguments, {'keyId': keyId});
  });

  for (final code in [
    'device_identity_not_enrolled',
    'device_identity_unavailable',
    'device_identity_locked',
    'device_identity_busy',
  ]) {
    test(
      'creation preserves the native category $code without fake success',
      () async {
        reply = (_) async => throw PlatformException(code: code);
        await expectLater(keys.create(keyId), platformCode(code));
        expect(calls.map((c) => c.method), ['create']);
      },
    );
  }

  test(
    'sign uses a base64 UTF-8 challenge and validates the real P-256 proof',
    () async {
      reply = (_) async => proof(message);
      final signature = await keys.sign(keyId, publicKey, message);
      expect(signature, signVector(BigInt.from(11), message));
      expect(calls.map((c) => c.method), ['sign']);
      expect(calls.single.arguments, {
        'keyId': keyId,
        'challenge': base64Encode(utf8.encode(message)),
      });
    },
  );
  for (final field in ['keyId', 'publicKey', 'signature']) {
    test(
      'sign rejects a changed $field instead of accepting native metadata alone',
      () async {
        reply = (_) async => {
          ...proof(message),
          field: 'altered-public-vector',
        };
        await expectLater(
          keys.sign(keyId, publicKey, message),
          stateCode('device_identity_signature_invalid'),
        );
        expect(calls.map((c) => c.method), ['sign']);
      },
    );
  }
  test(
    'null proof is rejected without deleting or recreating a published key',
    () async {
      reply = (_) async => null;
      await expectLater(
        keys.sign(keyId, publicKey, message),
        stateCode('device_identity_signature_invalid'),
      );
      expect(calls.map((c) => c.method), ['sign']);
    },
  );
  test('a valid signature for a different challenge is rejected', () async {
    reply = (_) async => proof(otherMessage);
    await expectLater(
      keys.sign(keyId, publicKey, message),
      stateCode('device_identity_signature_invalid'),
    );
    expect(calls.map((c) => c.method), ['sign']);
  });
  test(
    'only positively reported key loss maps to IdentityKeyUnavailable',
    () async {
      reply = (_) async =>
          throw PlatformException(code: 'device_identity_key_unavailable');
      await expectLater(
        keys.sign(keyId, publicKey, message),
        throwsA(isA<IdentityKeyUnavailable>()),
      );
      expect(calls.map((c) => c.method), ['sign']);
    },
  );
  for (final code in [
    'device_identity_cancelled',
    'device_identity_locked',
    'device_identity_not_enrolled',
    'device_identity_unavailable',
    'device_identity_busy',
    'device_identity_failed',
  ]) {
    test(
      '$code does not silently become missing-key recovery or a retry',
      () async {
        reply = (_) async => throw PlatformException(code: code);
        await expectLater(
          keys.sign(keyId, publicKey, message),
          platformCode(code),
        );
        expect(calls.map((c) => c.method), ['sign']);
      },
    );
  }
  test('explicit retry after cancellation may succeed, without creating another key', () async {
    var first = true;
    reply = (_) async {
      if (first) {
        first = false;
        throw PlatformException(code: 'device_identity_cancelled');
      }
      return proof(freshMessage);
    };
    await expectLater(
      keys.sign(keyId, publicKey, message),
      platformCode('device_identity_cancelled'),
    );
    expect(
      await keys.sign(keyId, publicKey, freshMessage),
      signVector(BigInt.from(11), freshMessage),
    );
    expect(calls.map((c) => c.method), ['sign', 'sign']);
  });
  test('missing platform bridge cannot report successful enrollment', () async {
    messenger.setMockMethodCallHandler(NativeIdentityDeviceKeys.channel, null);
    await expectLater(
      keys.create(keyId),
      throwsA(isA<MissingPluginException>()),
    );
    expect(calls, isEmpty);
  });
}

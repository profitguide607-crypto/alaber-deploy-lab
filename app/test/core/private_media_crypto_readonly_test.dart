import 'dart:convert';
import 'dart:typed_data';

import 'package:app/core/media/private_media_crypto.dart';
import 'package:app/core/media/private_media_keys.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final scope = PrivateMediaScope('workspace', 'owner', 'company');
  final key = Uint8List.fromList(List.generate(32, (i) => i));
  final crypto = PrivateMediaCipher();
  final aad = {'scope': scope.digest, 'operation': 'a' * 64};
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  test(
    'AES-GCM roundtrip authenticates exact bytes and context without a server',
    () async {
      final bytes = Uint8List.fromList([1, 2, 3, 4, 5]);
      final sealed = await crypto.seal(key, bytes, aad);
      expect(await crypto.open(key, sealed, aad), bytes);
      expect(key, List.generate(32, (i) => i));
    },
  );
  for (final field in ['nonce', 'ciphertext', 'tag']) {
    test('tampered $field cannot produce plaintext', () async {
      final sealed = await crypto.seal(key, [1, 2, 3], aad);
      final bytes = base64Decode(sealed[field] as String);
      bytes[0] ^= 1;
      sealed[field] = base64Encode(bytes);
      await expectLater(crypto.open(key, sealed, aad), throwsStateError);
    });
  }
  test('different authenticated context fails closed', () async {
    final sealed = await crypto.seal(key, [1, 2, 3], aad);
    await expectLater(
      crypto.open(key, sealed, {'scope': 'foreign', 'operation': 'a' * 64}),
      throwsStateError,
    );
  });
  for (final field in ['nonce', 'tag', 'ciphertext']) {
    test('oversized $field is bounded before decoding', () async {
      final sealed = await crypto.seal(key, [1, 2, 3], aad);
      sealed[field] =
          'A' *
          (field == 'ciphertext'
              ? ((privateMediaMaxBytes + 8192 + 2) ~/ 3) * 4 + 4
              : 100);
      await expectLater(crypto.open(key, sealed, aad), throwsStateError);
    });
  }
  test('separate MAC purpose cannot impersonate a completion receipt', () {
    final token = crypto.authenticate(key, 'audit', aad);
    expect(crypto.authentic(key, 'receipt', aad, token), false);
    expect(crypto.authentic(key, 'audit', aad, token), true);
  });
  for (final encoded in [
    null,
    'not-base64',
    'A' * 44,
    base64Encode(Uint8List(31)),
    base64Encode(Uint8List(33)),
  ]) {
    test('secure adapter rejects missing or malformed provisioned key without writing a new one', () async {
      final name = 'alaber.private_media_key.v1.${scope.digest}';
      FlutterSecureStorage.setMockInitialValues({name: ?encoded});
      await expectLater(SecurePrivateMediaKeys().load(scope), throwsStateError);
      expect(await const FlutterSecureStorage().readAll(), {name: ?encoded});
    });
  }
  test('secure adapter reads only exact scope, returns fresh copies, and never reuses session tokens', () async {
    final name = 'alaber.private_media_key.v1.${scope.digest}',
        encoded = base64Encode(key);
    FlutterSecureStorage.setMockInitialValues({
      name: encoded,
      'alaber.session.v2': 'public-test-session-not-a-key',
    });
    final first = await SecurePrivateMediaKeys().load(scope);
    first[0] ^= 255;
    expect(await SecurePrivateMediaKeys().load(scope), key);
    await expectLater(
      SecurePrivateMediaKeys().load(
        PrivateMediaScope('workspace', 'other', 'company'),
      ),
      throwsStateError,
    );
    expect((await const FlutterSecureStorage().readAll()).length, 2);
  });
}

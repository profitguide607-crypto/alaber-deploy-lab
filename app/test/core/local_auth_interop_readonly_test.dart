import 'dart:convert';

import 'package:app/core/session/local_auth_service.dart';
import 'package:app/core/session/session_storage.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';

// Public cryptographic vector only; no account, database, role or business data.
const _record =
    '{"salt":"AAECAwQFBgcICQoLDA0ODw==","hash":"HCj0jJn1W6TgoPUafbSddyMmYHwPjDnxmw7FcCGJWEs="}';
const _password = 'public-interop-vector-only-π';

class _InteropStorage implements LocalCredentialStorage {
  _InteropStorage(this.record, {this.changeAfterFirstRead = false});
  final String record;
  final bool changeAfterFirstRead;
  int reads = 0;
  @override
  Future<String?> readLocalCredential(String identifier) async {
    reads++;
    return changeAfterFirstRead && reads > 1 ? 'revoked-record' : record;
  }

  @override
  Future<void> writeLocalCredential(String identifier, String encoded) async =>
      throw StateError('readonly_credential_vector');
}

void main() {
  test(
    'binding captures unchanged verifier only after password verification',
    () async {
      final storage = _InteropStorage(_record);
      final auth = LocalAuthService(storage);
      expect(
        await auth.credentialForBinding(
          'public-vector',
          _password,
          isCurrent: () => true,
        ),
        _record,
      );
      expect(storage.reads, 2);
      expect(
        await auth.credentialForBinding(
          'public-vector',
          'incorrect',
          isCurrent: () => true,
        ),
        isNull,
      );
      expect(storage.reads, 3);
    },
  );
  test(
    'binding cannot read secure storage for an already stale owner context',
    () async {
      final storage = _InteropStorage(_record);
      await expectLater(
        LocalAuthService(storage).credentialForBinding(
          'public-vector',
          _password,
          isCurrent: () => false,
        ),
        throwsStateError,
      );
      expect(storage.reads, 0);
    },
  );
  test('binding rejects context revocation after the derivation', () async {
    final storage = _InteropStorage(_record);
    var checks = 0;
    await expectLater(
      LocalAuthService(storage).credentialForBinding(
        'public-vector',
        _password,
        isCurrent: () => checks++ < 2,
      ),
      throwsStateError,
    );
    expect(storage.reads, 1);
  });
  test(
    'binding rejects a credential replaced while verification was pending',
    () async {
      final storage = _InteropStorage(_record, changeAfterFirstRead: true);
      await expectLater(
        LocalAuthService(storage).credentialForBinding(
          'public-vector',
          _password,
          isCurrent: () => true,
        ),
        throwsStateError,
      );
      expect(storage.reads, 2);
    },
  );
  test(
    'existing LocalAuthService accepts fixed cross-runtime Argon2id vector',
    () async {
      const password = 'public-interop-vector-only-π';
      final salt = List<int>.generate(16, (index) => index);
      final key = await Argon2id(
        memory: 19456,
        iterations: 2,
        parallelism: 1,
        hashLength: 32,
      ).deriveKeyFromPassword(password: password, nonce: salt);
      final encoded = jsonEncode({
        'salt': base64Encode(salt),
        'hash': base64Encode(await key.extractBytes()),
      });
      final auth = LocalAuthService(_InteropStorage(encoded));
      expect(await auth.verify('public-vector', password), isTrue);
      expect(await auth.verify('public-vector', '$password-wrong'), isFalse);
      expect(
        encoded,
        '{"salt":"AAECAwQFBgcICQoLDA0ODw==","hash":"HCj0jJn1W6TgoPUafbSddyMmYHwPjDnxmw7FcCGJWEs="}',
      );
    },
  );
}

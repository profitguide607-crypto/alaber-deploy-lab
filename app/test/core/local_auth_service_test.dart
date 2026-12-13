import 'package:app/core/session/local_auth_service.dart';
import 'package:app/core/session/session_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class _CredentialMemory implements LocalCredentialStorage {
  final Map<String, String> values = {};
  @override
  Future<String?> readLocalCredential(String identifier) async =>
      values[identifier.trim().toLowerCase()];
  @override
  Future<void> writeLocalCredential(String identifier, String encoded) async =>
      values[identifier.trim().toLowerCase()] = encoded;
}

void main() {
  test('stores only an Argon2id verifier and verifies the exact password', () async {
    final storage = _CredentialMemory();
    final auth = LocalAuthService(storage);
    await auth.rememberVerifiedPassword('User@example.test', 'correct horse battery staple');

    expect(storage.values.keys, ['user@example.test']);
    expect(storage.values.values.single, isNot(contains('correct horse battery staple')));
    expect(await auth.verify('user@example.test', 'correct horse battery staple'), isTrue);
    expect(await auth.verify('user@example.test', 'wrong password'), isFalse);
    expect(await auth.verify('absent@example.test', 'correct horse battery staple'), isFalse);
  });

  test('rejects malformed local credential records', () async {
    final storage = _CredentialMemory()..values['user@example.test'] = 'not-json';
    expect(
      await LocalAuthService(storage).verify('user@example.test', 'password'),
      isFalse,
    );
  });
}

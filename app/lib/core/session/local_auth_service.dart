import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

import 'session_storage.dart';

class LocalAuthService {
  LocalAuthService(this._storage);

  final LocalCredentialStorage _storage;
  static const _memoryKiB = 19456;
  static const _iterations = 2;
  static const _parallelism = 1;
  static final _argon = Argon2id(
    memory: _memoryKiB,
    iterations: _iterations,
    parallelism: _parallelism,
    hashLength: 32,
  );

  Future<void> rememberVerifiedPassword(
    String identifier,
    String password,
  ) async {
    final salt = List<int>.generate(16, (_) => Random.secure().nextInt(256));
    final hash = await _argon.deriveKeyFromPassword(
      password: password,
      nonce: salt,
    );
    await _storage.writeLocalCredential(
      identifier,
      jsonEncode({
        'salt': base64Encode(salt),
        'hash': base64Encode(await hash.extractBytes()),
      }),
    );
  }

  /// An unreferenced staged record cannot change a login. Publish its random
  /// identifier in the guarded SQLite user record only after all checks pass.
  Future<String> stagePassword(
    String userId,
    String password, {
    required void Function() assertCurrent,
  }) async {
    assertCurrent();
    final key =
        'credential-v1:$userId:${List.generate(24, (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';
    final salt = List<int>.generate(16, (_) => Random.secure().nextInt(256));
    final hash = await _argon.deriveKeyFromPassword(
      password: password,
      nonce: salt,
    );
    final bytes = await hash.extractBytes();
    assertCurrent();
    await _storage.writeLocalCredential(
      key,
      jsonEncode({'salt': base64Encode(salt), 'hash': base64Encode(bytes)}),
    );
    assertCurrent();
    return key;
  }

  Future<bool> hasCredential(String identifier) async =>
      await _storage.readLocalCredential(identifier) != null;

  Future<bool> verify(String identifier, String password) async =>
      _verifyRecord(await _storage.readLocalCredential(identifier), password);

  /// App-private input to the future owner-authorized authority binding flow.
  /// Returns the unchanged verifier, never a password. No role, session, data or
  /// credential is written. The caller must bind isCurrent to owner/workspace.
  Future<String?> credentialForBinding(
    String identifier,
    String password, {
    required bool Function() isCurrent,
  }) async {
    if (!isCurrent()) throw StateError('credential_binding_context_changed');
    final encoded = await _storage.readLocalCredential(identifier);
    if (!isCurrent()) throw StateError('credential_binding_context_changed');
    if (!await _verifyRecord(encoded, password)) return null;
    if (!isCurrent()) throw StateError('credential_binding_context_changed');
    final current = await _storage.readLocalCredential(identifier);
    if (!isCurrent() || current != encoded) {
      throw StateError('credential_binding_context_changed');
    }
    return encoded;
  }

  Future<bool> _verifyRecord(String? encoded, String password) async {
    if (encoded == null) return false;
    try {
      final record = jsonDecode(encoded) as Map<String, dynamic>;
      final salt = base64Decode(record['salt'] as String);
      final expected = base64Decode(record['hash'] as String);
      if (salt.length != 16 || expected.length != 32) return false;
      final actual = await _argon.deriveKeyFromPassword(
        password: password,
        nonce: salt,
      );
      final bytes = await actual.extractBytes();
      var difference = 0;
      for (var i = 0; i < expected.length; i++) {
        difference |= expected[i] ^ bytes[i];
      }
      return difference == 0;
    } catch (_) {
      return false;
    }
  }
}

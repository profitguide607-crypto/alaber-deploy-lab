import 'dart:convert';

import 'guest_authority_binding.dart';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SessionTokens {
  const SessionTokens({
    required this.accessToken,
    required this.refreshToken,
    this.authority,
  });
  final String? authority;
  final String accessToken;
  final String refreshToken;
}

abstract interface class SessionStorage {
  Future<SessionTokens?> read();
  Future<void> write(SessionTokens tokens, {bool? persist});
  Future<void> clear();
}

/// Optional atomic mutation boundary for refresh vs. logout/account switching.
abstract interface class ConditionalSessionStorage {
  Future<bool> replaceIfCurrent(
    SessionTokens expected,
    SessionTokens replacement,
  );
}

abstract interface class LocalCredentialStorage {
  Future<String?> readLocalCredential(String identifier);
  Future<void> writeLocalCredential(String identifier, String encoded);
}

abstract interface class GuestCredentialStorage {
  Future<GuestAuthorityBinding?> readGuestBinding(GuestBindingScope scope);
  Future<void> writeGuestBinding(GuestAuthorityBinding binding);
}

/// Uses the platform secure-storage implementation; on Web it relies on the
/// plugin's WebCrypto-encrypted local storage and must be served over HTTPS.
/// It is not HttpOnly and does not defend against same-origin XSS.
class SecureSessionStorage
    implements
        SessionStorage,
        LocalCredentialStorage,
        GuestCredentialStorage,
        ConditionalSessionStorage {
  SecureSessionStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;
  Future<void> _mutations = Future<void>.value();
  Future<T> _mutate<T>(Future<T> Function() action) {
    final result = _mutations.then((_) => action());
    _mutations = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  @override
  Future<bool> replaceIfCurrent(
    SessionTokens expected,
    SessionTokens replacement,
  ) => _mutate(() async {
    final current = await read();
    if (current == null ||
        current.authority != expected.authority ||
        current.accessToken != expected.accessToken ||
        current.refreshToken != expected.refreshToken) {
      return false;
    }
    await _writeTokens(replacement);
    return true;
  });

  SessionTokens? _ephemeral;
  bool _persist = true;
  static const _sessionKey = 'alaber.session.v2';
  static const _accessKey = 'alaber.access_token';
  static const _refreshKey = 'alaber.refresh_token';
  String _localCredentialKey(String identifier) =>
      'alaber.local_auth.${sha256.convert(utf8.encode(identifier.trim().toLowerCase()))}';

  @override
  Future<String?> readLocalCredential(String identifier) =>
      _storage.read(key: _localCredentialKey(identifier));

  @override
  Future<void> writeLocalCredential(String identifier, String encoded) =>
      _storage.write(key: _localCredentialKey(identifier), value: encoded);

  String _guestBindingKey(GuestBindingScope scope) =>
      'alaber.guest_binding.v1.${sha256.convert(utf8.encode(scope.storageScope))}';

  @override
  Future<GuestAuthorityBinding?> readGuestBinding(
    GuestBindingScope scope,
  ) async {
    final encoded = await _storage.read(key: _guestBindingKey(scope));
    return encoded == null ? null : GuestAuthorityBinding.parse(encoded, scope);
  }

  @override
  Future<void> writeGuestBinding(GuestAuthorityBinding binding) => _storage
      .write(key: _guestBindingKey(binding.scope), value: binding.encode());

  @override
  Future<SessionTokens?> read() async {
    if (!_persist) return _ephemeral;
    final encoded = await _storage.read(key: _sessionKey);
    if (encoded != null) {
      final value = jsonDecode(encoded);
      if (value is! Map ||
          value['schema'] != 2 ||
          value['accessToken'] is! String ||
          value['refreshToken'] is! String ||
          (value['authority'] != null && value['authority'] is! String)) {
        throw const FormatException('session_record_invalid');
      }
      return SessionTokens(
        accessToken: value['accessToken'] as String,
        refreshToken: value['refreshToken'] as String,
        authority: value['authority'] as String?,
      );
    }
    // Legacy tokens are preserved, but their issuing server cannot be inferred.
    final access = await _storage.read(key: _accessKey);
    final refresh = await _storage.read(key: _refreshKey);
    if (access == null || refresh == null) return null;
    return SessionTokens(accessToken: access, refreshToken: refresh);
  }

  @override
  Future<void> write(SessionTokens tokens, {bool? persist}) =>
      _mutate(() => _writeTokens(tokens, persist: persist));

  Future<void> _writeTokens(SessionTokens tokens, {bool? persist}) async {
    _persist = persist ?? _persist;
    if (!_persist) {
      _ephemeral = tokens;
      await _storage.delete(key: _sessionKey);
      await _storage.delete(key: _accessKey);
      await _storage.delete(key: _refreshKey);
      return;
    }
    _ephemeral = null;
    // One record prevents mixing issuer and tokens across interrupted writes.
    await _storage.write(
      key: _sessionKey,
      value: jsonEncode({
        'schema': 2,
        'authority': tokens.authority,
        'accessToken': tokens.accessToken,
        'refreshToken': tokens.refreshToken,
      }),
    );
    await _storage.delete(key: _accessKey);
    await _storage.delete(key: _refreshKey);
  }

  @override
  Future<void> clear() => _mutate(_clearTokens);

  Future<void> _clearTokens() async {
    _ephemeral = null;
    _persist = true;
    await _storage.delete(key: _sessionKey);
    await _storage.delete(key: _accessKey);
    await _storage.delete(key: _refreshKey);
  }
}

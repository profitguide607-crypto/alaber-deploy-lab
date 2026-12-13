import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'private_media_crypto.dart';

/// INACTIVE, read-only adapter. No key generation, recovery, implicit rotation,
/// session credential reuse, export, backup upload or server key transport.
/// Provisioning/recovery need their own reviewed and explicitly approved flow.
/// Native protection depends on the platform keystore; Web storage is not
/// hardware-backed and does not protect from a same-origin script compromise.
class SecurePrivateMediaKeys implements PrivateMediaKeySource {
  SecurePrivateMediaKeys({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;
  @override
  Future<Uint8List> load(PrivateMediaScope scope) async {
    final encoded = await _storage.read(
      key: 'alaber.private_media_key.v1.${scope.digest}',
    );
    if (encoded == null || encoded.length != 44) privateMediaConflict();
    try {
      final bytes = base64Decode(encoded);
      if (bytes.length != 32 || base64Encode(bytes) != encoded) {
        bytes.fillRange(0, bytes.length, 0);
        privateMediaConflict();
      }
      return bytes;
    } catch (_) {
      privateMediaConflict();
    }
  }
}

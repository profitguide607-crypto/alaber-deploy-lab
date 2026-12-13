import 'dart:convert';

import 'package:flutter/services.dart';

import 'device_identity_crypto.dart';

class IdentityDeviceKey {
  const IdentityDeviceKey(
    this.id,
    this.publicKey, {
    required this.hardwareBacked,
    this.kind = 'native-hardware',
  });
  final String id, publicKey;
  final bool hardwareBacked;
  final String kind;
  bool get supportedUserVerification =>
      (kind == 'native-hardware' && hardwareBacked) || kind == 'webauthn-uv';
}

abstract interface class IdentityDeviceKeys {
  Future<IdentityDeviceKey> create(String keyId);
  Future<String> sign(String keyId, String publicKey, String message);
  Future<void> delete(String keyId);
}

/// Only a positively identified missing/invalidated platform key may trigger
/// same-device repair. Cancellation, lockout and malformed proofs never do.
class IdentityKeyUnavailable implements Exception {
  const IdentityKeyUnavailable();
}

class NativeIdentityDeviceKeys implements IdentityDeviceKeys {
  const NativeIdentityDeviceKeys();
  static const channel = MethodChannel('com.alaber.app/device_identity_v1');
  @override
  Future<IdentityDeviceKey> create(String keyId) async {
    final result = await channel.invokeMapMethod<String, dynamic>('create', {
      'keyId': keyId,
    });
    if (result == null ||
        result['keyId'] != keyId ||
        result['privateKeyExported'] != false ||
        result['userAuthenticationRequired'] != true ||
        result['hardwareBacked'] != true ||
        result['publicKey'] is! String) {
      // Only the newly generated, unreferenced key may be cleaned up.
      try {
        await delete(keyId);
      } catch (_) {
        /* no published account references it */
      }
      identityFail('device_identity_hardware_required');
    }
    identityPublicKey(result['publicKey'] as String);
    return IdentityDeviceKey(
      keyId,
      result['publicKey'] as String,
      hardwareBacked: true,
    );
  }

  @override
  Future<String> sign(String keyId, String publicKey, String message) async {
    Map<String, dynamic>? result;
    try {
      result = await channel.invokeMapMethod<String, dynamic>('sign', {
        'keyId': keyId,
        'challenge': base64Encode(utf8.encode(message)),
      });
    } on PlatformException catch (error) {
      if (error.code == 'device_identity_key_unavailable') {
        throw const IdentityKeyUnavailable();
      }
      rethrow;
    }
    if (result == null ||
        result['keyId'] != keyId ||
        result['publicKey'] != publicKey ||
        result['signature'] is! String ||
        !identityVerify(publicKey, message, result['signature'] as String)) {
      identityFail('device_identity_signature_invalid');
    }
    return result['signature'] as String;
  }

  @override
  Future<void> delete(String keyId) =>
      channel.invokeMethod<void>('delete', {'keyId': keyId});
}

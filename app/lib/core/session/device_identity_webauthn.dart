import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart';

import 'device_identity_crypto.dart';

/// Pure verification of a WebAuthn assertion, not an attestation of hardware.
/// The expected origin is supplied by the PLATFORM, never by the assertion.
bool identityVerifyWebAuthn(
  String key,
  String message,
  String proof, {
  required String expectedOrigin,
}) {
  try {
    if (!proof.startsWith('WA1.') || proof.length > 18000) return false;
    final origin = Uri.parse(expectedOrigin);
    if (origin.scheme != 'https' ||
        origin.host.isEmpty ||
        origin.userInfo.isNotEmpty ||
        origin.path.isNotEmpty ||
        origin.hasQuery ||
        origin.hasFragment) {
      return false;
    }
    final value = jsonDecode(
      utf8.decode(identityB64(proof.substring(4), 12000)),
    );
    if (value is! Map ||
        value.length != 3 ||
        value['client'] is! String ||
        value['authenticator'] is! String ||
        value['signature'] is! String) {
      return false;
    }
    final client = identityB64(value['client'] as String, 4096);
    final data = jsonDecode(utf8.decode(client));
    final challenge = base64UrlEncode(utf8.encode(message)).replaceAll('=', '');
    if (data is! Map ||
        data['type'] != 'webauthn.get' ||
        data['challenge'] != challenge ||
        data['origin'] != expectedOrigin ||
        (data.containsKey('crossOrigin') && data['crossOrigin'] != false) ||
        data.containsKey('topOrigin')) {
      return false;
    }
    final auth = identityB64(value['authenticator'] as String, 2048);
    if (auth.length < 37 ||
        (auth[32] & 5) != 5 ||
        (auth[32] & 0x40) != 0 ||
        ((auth[32] & 0x10) != 0 && (auth[32] & 8) == 0)) {
      return false;
    }
    final rp = sha256.convert(utf8.encode(origin.host)).bytes;
    var diff = 0;
    for (var i = 0; i < 32; i++) {
      diff |= auth[i] ^ rp[i];
    }
    if (diff != 0) return false;
    final signer = ECDSASigner(SHA256Digest())
      ..init(false, PublicKeyParameter<ECPublicKey>(identityPublicKey(key)));
    return signer.verifySignature(
      Uint8List.fromList([...auth, ...sha256.convert(client).bytes]),
      identitySignature(value['signature'] as String),
    );
  } catch (_) {
    return false;
  }
}

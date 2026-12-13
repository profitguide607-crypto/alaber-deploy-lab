import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart';

import 'device_identity_webauthn.dart';
import 'device_identity_origin_stub.dart'
    if (dart.library.js_interop) 'device_identity_origin_web.dart';

String identityRandom() => List.generate(
  32,
  (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
).join();
String identityDigest(Object value) =>
    sha256.convert(utf8.encode(jsonEncode(value))).toString();
Never identityFail([String reason = 'device_identity_invalid']) =>
    throw StateError(reason);
bool identityEqual(String a, String b) {
  if (a.length != b.length) return false;
  var difference = 0;
  for (var i = 0; i < a.length; i++) {
    difference |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return difference == 0;
}

List<int> identityB64(String value, int max) {
  try {
    if (value.length > max * 2) identityFail();
    final bytes = base64Decode(value);
    if (bytes.length > max || base64Encode(bytes) != value) identityFail();
    return bytes;
  } catch (_) {
    identityFail();
  }
}

ECPublicKey identityPublicKey(String encoded) {
  final bytes = identityB64(encoded, 91);
  const prefix = '3059301306072a8648ce3d020106082a8648ce3d030107034200';
  final head = bytes
      .take(26)
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();
  if (bytes.length != 91 || head != prefix) identityFail();
  final curve = ECDomainParameters('prime256v1');
  final point = curve.curve.decodePoint(Uint8List.fromList(bytes.sublist(26)));
  if (point == null || point.isInfinity) identityFail();
  return ECPublicKey(point, curve);
}

ECSignature identitySignature(String encoded) {
  final bytes = identityB64(encoded, 72);
  if (bytes.length < 8 || bytes[0] != 0x30 || bytes[1] != bytes.length - 2) {
    identityFail();
  }
  var offset = 2;
  BigInt integer() {
    if (offset + 2 > bytes.length || bytes[offset++] != 2) identityFail();
    final n = bytes[offset++];
    if (n < 1 ||
        n > 33 ||
        offset + n > bytes.length ||
        bytes[offset] >= 128 ||
        (n > 1 && bytes[offset] == 0 && bytes[offset + 1] < 128)) {
      identityFail();
    }
    var value = BigInt.zero;
    for (final b in bytes.sublist(offset, offset + n)) {
      value = (value << 8) | BigInt.from(b);
    }
    offset += n;
    return value;
  }

  final result = ECSignature(integer(), integer());
  final order = ECDomainParameters('prime256v1').n;
  if (offset != bytes.length ||
      result.r <= BigInt.zero ||
      result.s <= BigInt.zero ||
      result.r >= order ||
      result.s >= order) {
    identityFail();
  }
  return result;
}

bool identityVerify(String publicKey, String message, String signature) {
  if (signature.startsWith('WA1.')) {
    final origin = identityBrowserOrigin;
    return origin != null &&
        identityVerifyWebAuthn(
          publicKey,
          message,
          signature,
          expectedOrigin: origin,
        );
  }
  try {
    final signer = ECDSASigner(SHA256Digest())
      ..init(
        false,
        PublicKeyParameter<ECPublicKey>(identityPublicKey(publicKey)),
      );
    return signer.verifySignature(
      Uint8List.fromList(utf8.encode(message)),
      identitySignature(signature),
    );
  } catch (_) {
    return false;
  }
}

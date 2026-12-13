import 'dart:convert';

import 'package:crypto/crypto.dart' as p;
import 'package:cryptography/cryptography.dart' as c;

List<int> _secret(String value) {
  if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(value)) {
    throw StateError('native_identity_secret_invalid');
  }
  return List.generate(
    32,
    (i) => int.parse(value.substring(i * 2, i * 2 + 2), radix: 16),
  );
}

String _mac(String secret, String direction, String workspace, String value) =>
    p.Hmac(
      p.sha256,
      _secret(secret),
    ).convert(utf8.encode('$direction\u0000$workspace\u0000$value')).toString();

Future<Map<String, dynamic>> sealNativeIdentityPayload(
  Map<String, dynamic> payload,
  String secret,
  String workspace,
) async {
  final nonce = _secret(secret);
  final key = p.Hmac(
    p.sha256,
    nonce,
  ).convert(utf8.encode('alaber-native-identity-aead-v1')).bytes;
  final plain = utf8.encode(jsonEncode(payload));
  if (plain.length > 768 * 1024) {
    throw StateError('native_identity_transfer_batch_too_large');
  }
  try {
    final box = await c.AesGcm.with256bits().encrypt(
      plain,
      secretKey: c.SecretKey(key),
      aad: utf8.encode(workspace),
    );
    final sealed = jsonEncode({
      'iv': base64Encode(box.nonce),
      'ciphertext': base64Encode(box.cipherText),
      'tag': base64Encode(box.mac.bytes),
    });
    return {
      'protocol': 'native-identity-sealed-v1',
      'sealedJson': sealed,
      'proof': _mac(secret, 'request', workspace, sealed),
    };
  } finally {
    plain.fillRange(0, plain.length, 0);
    nonce.fillRange(0, nonce.length, 0);
  }
}

Map<String, dynamic> openNativeIdentityReceipt(
  Map<String, dynamic> wire,
  String secret,
  String workspace,
) {
  final text = wire['receiptJson'], proof = wire['proof'];
  if (wire.length != 3 ||
      wire['protocol'] != 'native-identity-sealed-ack-v1' ||
      text is! String ||
      utf8.encode(text).length > 8192 ||
      proof is! String ||
      !RegExp(r'^[a-f0-9]{64}$').hasMatch(proof)) {
    throw StateError('native_identity_receipt_not_authenticated');
  }
  final expected = _mac(secret, 'response', workspace, text);
  var different = 0;
  for (var i = 0; i < 64; i++) {
    different |= proof.codeUnitAt(i) ^ expected.codeUnitAt(i);
  }
  if (different != 0) {
    throw StateError('native_identity_receipt_not_authenticated');
  }
  final result = jsonDecode(text);
  if (result is! Map<String, dynamic>) {
    throw StateError('native_identity_receipt_not_authenticated');
  }
  return result;
}

import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart' as h;
import 'package:cryptography/cryptography.dart';

// INACTIVE data-only client for the EXISTING witness wire protocol.
Never witnessFail() => throw StateError('data_witness_fresh_review_required');
String witnessCanonical(Object? v, [int depth = 0]) {
  if (depth > 32) witnessFail();
  if (v == null || v is bool || v is String) return jsonEncode(v);
  if (v is int && v.abs() <= 9007199254740991) return '$v';
  if (v is List && v.length <= 10000) {
    return '[${v.map((x) => witnessCanonical(x, depth + 1)).join(',')}]';
  }
  if (v is Map<String, dynamic> && v.length <= 64) {
    final keys = v.keys.toList()..sort();
    return '{${keys.map((k) => '${jsonEncode(k)}:${witnessCanonical(v[k], depth + 1)}').join(',')}}';
  }
  witnessFail();
}

Map<String, dynamic> witnessCopy(Map<String, dynamic> value) =>
    jsonDecode(witnessCanonical(value)) as Map<String, dynamic>;
String witnessDigest(Object? value) =>
    h.sha256.convert(utf8.encode(witnessCanonical(value))).toString();
String witnessRandom() => List.generate(
  32,
  (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
).join();
String witnessB64(List<int> b) => base64UrlEncode(b).replaceAll('=', '');
List<int> witnessDecode(String v) {
  try {
    if (v.length > 262144) witnessFail();
    final bytes = base64Url.decode(base64Url.normalize(v));
    if (witnessB64(bytes) != v) witnessFail();
    return bytes;
  } catch (_) {
    witnessFail();
  }
}

const witnessZero =
    '0000000000000000000000000000000000000000000000000000000000000000';
String witnessMac(List<int> key, Object? value) => h.Hmac(
  h.sha256,
  key,
).convert(utf8.encode(witnessCanonical(value))).toString();
bool witnessEqual(String a, Object? b) {
  if (b is! String || b.length != a.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return diff == 0;
}

Future<Map<String, dynamic>> witnessVerify(
  Map<String, dynamic> raw,
  List<int> public,
) async {
  final body = witnessCopy(raw), signature = body.remove('signature');
  if (signature is! String ||
      signature.length != 86 ||
      utf8.encode(witnessCanonical(raw)).length > 8192) {
    witnessFail();
  }
  if (!await Ed25519().verify(
    utf8.encode(witnessCanonical(body)),
    signature: Signature(
      witnessDecode(signature),
      publicKey: SimplePublicKey(public, type: KeyPairType.ed25519),
    ),
  )) {
    witnessFail();
  }
  return body;
}

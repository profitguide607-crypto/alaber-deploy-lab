import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as hash;
import 'package:cryptography/cryptography.dart';

// INACTIVE CANDIDATE: not wired to repositories, widgets, sync or chat.
// No network, secret provisioning, alternative database or generic sync path.
const privateMediaMaxBytes = 4 * 1024 * 1024;
Never privateMediaConflict() =>
    throw StateError('private_media_fresh_review_required');
String privateMediaHash(Object value) =>
    hash.sha256.convert(utf8.encode(jsonEncode(value))).toString();
String privateMediaBytesHash(List<int> value) =>
    hash.sha256.convert(value).toString();
String privateMediaRandomId() => List.generate(
  32,
  (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
).join();

class PrivateMediaScope {
  PrivateMediaScope(this.workspace, this.principal, this.company) {
    if ([
      workspace,
      principal,
      company,
    ].any((s) => !RegExp(r'^[A-Za-z0-9._:-]{1,160}$').hasMatch(s))) {
      privateMediaConflict();
    }
  }
  final String workspace, principal, company;
  String get digest => privateMediaHash([workspace, principal, company]);
}

/// Return a fresh caller-owned 32-byte copy; no missing-key fallback is allowed.
abstract interface class PrivateMediaKeySource {
  Future<Uint8List> load(PrivateMediaScope scope);
}

class PrivateMediaCipher {
  final _aes = AesGcm.with256bits();
  String authenticate(Uint8List key, String kind, Object payload) {
    if (key.length != 32) privateMediaConflict();
    return hash.Hmac(hash.sha256, key)
        .convert(
          utf8.encode(
            'private-media-v1\u0000$kind\u0000${jsonEncode(payload)}',
          ),
        )
        .toString();
  }

  bool authentic(Uint8List key, String kind, Object payload, Object? tag) {
    if (tag is! String || !RegExp(r'^[a-f0-9]{64}$').hasMatch(tag)) {
      return false;
    }
    final expected = authenticate(key, kind, payload);
    var difference = 0;
    for (var i = 0; i < expected.length; i++) {
      difference |= expected.codeUnitAt(i) ^ tag.codeUnitAt(i);
    }
    return difference == 0;
  }

  Future<Map<String, dynamic>> seal(
    Uint8List key,
    List<int> bytes,
    Object aad,
  ) async {
    if (key.length != 32) privateMediaConflict();
    final secret = SecretKey(key);
    try {
      final box = await _aes.encrypt(
        bytes,
        secretKey: secret,
        aad: utf8.encode(jsonEncode(aad)),
      );
      return {
        'nonce': base64Encode(box.nonce),
        'ciphertext': base64Encode(box.cipherText),
        'tag': base64Encode(box.mac.bytes),
      };
    } finally {
      secret.destroy();
    }
  }

  Future<Uint8List> open(
    Uint8List key,
    Map<String, dynamic> box,
    Object aad,
  ) async {
    if (key.length != 32 ||
        box.length != 3 ||
        !['nonce', 'ciphertext', 'tag'].every((k) => box[k] is String)) {
      privateMediaConflict();
    }
    final secret = SecretKey(key);
    try {
      List<int> decode(String name) {
        final text = box[name] as String;
        final maximum = name == 'ciphertext'
            ? ((privateMediaMaxBytes + 8192 + 2) ~/ 3) * 4
            : name == 'nonce'
            ? 16
            : 24;
        if (text.length > maximum) privateMediaConflict();
        final data = base64Decode(text);
        if (base64Encode(data) != text) privateMediaConflict();
        return data;
      }

      final nonce = decode('nonce'),
          tag = decode('tag'),
          cipher = decode('ciphertext');
      if (nonce.length != 12 ||
          tag.length != 16 ||
          cipher.length > privateMediaMaxBytes + 8192) {
        privateMediaConflict();
      }
      return Uint8List.fromList(
        await _aes.decrypt(
          SecretBox(cipher, nonce: nonce, mac: Mac(tag)),
          secretKey: secret,
          aad: utf8.encode(jsonEncode(aad)),
        ),
      );
    } catch (_) {
      privateMediaConflict();
    } finally {
      secret.destroy();
    }
  }
}

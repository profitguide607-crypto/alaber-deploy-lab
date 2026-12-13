import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:app/core/session/device_identity_crypto.dart';
import 'package:app/core/session/device_identity_webauthn.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pointycastle/export.dart';

import 'device_identity_test_support.dart';

void main() {
  final secret = BigInt.from(17), key = publicVector(BigInt.from(17));
  const origin = 'https://login.example.test',
      message = 'local-identity-random-challenge';
  String proof({
    String? clientOrigin,
    String? type,
    String? challenge,
    bool? crossOrigin,
    String? topOrigin,
    String? rp,
    int flags = 5,
    int? authLength,
    bool badSignature = false,
  }) {
    final client = utf8.encode(
      jsonEncode({
        'type': type ?? 'webauthn.get',
        'challenge':
            challenge ??
            base64UrlEncode(utf8.encode(message)).replaceAll('=', ''),
        'origin': clientOrigin ?? origin,
        'crossOrigin': crossOrigin ?? false,
        'topOrigin': ?topOrigin,
      }),
    );
    var auth = <int>[
      ...sha256.convert(utf8.encode(rp ?? 'login.example.test')).bytes,
      flags,
      0,
      0,
      0,
      0,
    ];
    if (authLength != null) auth = auth.take(authLength).toList();
    final signer = ECDSASigner(SHA256Digest(), HMac(SHA256Digest(), 64))
      ..init(
        true,
        PrivateKeyParameter<ECPrivateKey>(
          ECPrivateKey(secret, ECDomainParameters('prime256v1')),
        ),
      );
    final signature = signer.generateSignature(
      Uint8List.fromList([...auth, ...sha256.convert(client).bytes]),
    ) as ECSignature;
    final der = [...derInteger(signature.r), ...derInteger(signature.s)];
    final bytes = <int>[0x30, der.length, ...der];
    if (badSignature) bytes[bytes.length - 1] ^= 1;
    return 'WA1.${base64Encode(
          utf8.encode(
            jsonEncode({
              'client': base64Encode(client),
              'authenticator': base64Encode(auth),
              'signature': base64Encode(bytes),
            }),
          ),
        )}';
  }

  test('ES256 verifies authenticatorData plus SHA256(clientData), not raw challenge', () {
    expect(
      identityVerifyWebAuthn(key, message, proof(), expectedOrigin: origin),
      isTrue,
    );
    expect(
      identityVerify(key, message, proof()),
      isFalse,
    ); // native cannot accept a browser assertion
  });
  for (final vector in <String, String Function()>{
    'wrong origin': () => proof(clientOrigin: 'https://attacker.test'),
    'wrong RP hash': () => proof(rp: 'example.test'),
    'wrong challenge': () => proof(challenge: 'not-the-challenge'),
    'registration replay': () => proof(type: 'webauthn.create'),
    'no user presence': () => proof(flags: 4),
    'no user verification': () => proof(flags: 1),
    'backup-state without eligibility': () => proof(flags: 0x15),
    'attestation data in assertion': () => proof(flags: 0x45),
    'cross-origin iframe': () => proof(crossOrigin: true),
    'unexpected top origin': () => proof(topOrigin: origin),
    'truncated authenticator': () => proof(authLength: 34),
    'modified signature': () => proof(badSignature: true),
  }.entries) {
    test(
      'rejects ${vector.key}',
      () => expect(
        identityVerifyWebAuthn(
          key,
          message,
          vector.value(),
          expectedOrigin: origin,
        ),
        isFalse,
      ),
    );
  }
  test('wrong message and public key are rejected', () {
    expect(
      identityVerifyWebAuthn(
        key,
        'another-message',
        proof(),
        expectedOrigin: origin,
      ),
      isFalse,
    );
    expect(
      identityVerifyWebAuthn(
        publicVector(BigInt.from(18)),
        message,
        proof(),
        expectedOrigin: origin,
      ),
      isFalse,
    );
  });
  test('no insecure or path-bearing RP origin is accepted', () {
    for (final bad in [
      'http://login.example.test',
      'https://login.example.test/path',
      'https://u:p@login.example.test',
    ]) {
      expect(
        identityVerifyWebAuthn(key, message, proof(), expectedOrigin: bad),
        isFalse,
      );
    }
  });
  test(
    'synced passkey is allowed without falsely requiring hardware attestation',
    () {
      expect(
        identityVerifyWebAuthn(
          key,
          message,
          proof(flags: 0x1d),
          expectedOrigin: origin,
        ),
        isTrue,
      );
    },
  );
  final vectors = Platform.environment['ALABER_WEBAUTHN_BROWSER_VECTORS'];
  if (vectors != null) {
    test(
      'actual Chromium WebAuthn assertion verifies in Dart P256 verifier',
      () {
        final v = jsonDecode(File(vectors).readAsStringSync()) as Map;
        expect(
          identityVerifyWebAuthn(
            v['publicKey'] as String,
            v['message'] as String,
            v['proof'] as String,
            expectedOrigin: v['origin'] as String,
          ),
          isTrue,
        );
        expect(
          identityVerifyWebAuthn(
            v['publicKey'] as String,
            v['message'] as String,
            v['proof'] as String,
            expectedOrigin: 'https://different.test',
          ),
          isFalse,
        );
      },
    );
  }
}

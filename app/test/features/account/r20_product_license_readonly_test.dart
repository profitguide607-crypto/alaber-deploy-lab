import 'dart:convert';

import 'package:app/features/account/product_license.dart';
import 'package:app/features/account/product_license_store.dart';
import 'package:app/core/database/local_database.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';

class _NoDatabase implements LocalDatabase {
  _NoDatabase(this.document);
  final String? document;
  @override
  String? appSetting(String key) => document;
  @override
  dynamic noSuchMethod(Invocation call) => throw StateError('no_database_io');
}

void main() {
  final now = DateTime.utc(2026, 11, 7);
  late SimpleKeyPair key;
  late Map<String, dynamic> trust;
  setUpAll(() async {
    key = await Ed25519().newKeyPair();
    trust = {
      'keyId': 'test-only',
      'publicKeyBase64': base64Encode((await key.extractPublicKey()).bytes),
    };
  });
  Map<String, dynamic> payload() => {
    'protocol': ProductLicense.protocol,
    'product': 'alaber-b2b',
    'id': 'test-license',
    'workspace': 'test-workspace',
    'plan': 'trial',
    'issuedAt': '2026-11-07T00:00:00Z',
    'expiresAt': '2026-12-07T00:00:00Z',
    'maxCompanies': 1,
  };
  Future<String> signed(Map<String, dynamic> row) async {
    final bytes = utf8.encode(jsonEncode(row));
    final sig = await Ed25519().sign(bytes, keyPair: key);
    return jsonEncode({
      'keyId': 'test-only',
      'payload': base64Encode(bytes),
      'signature': base64Encode(sig.bytes),
    });
  }

  test('valid signed one-company trial verifies without state or activation writes', () async {
    final l = await ProductLicense.verify(
      await signed(payload()),
      'test-workspace',
      trust,
      now,
    );
    expect(l.maxCompanies, 1);
    expect(l.validAt(now), true);
    expect(l.validAt(DateTime.utc(2026, 12, 7)), false);
  });
  final cases = <String, Map<String, dynamic>>{
    'wrong workspace': {'workspace': 'foreign'},
    'wrong product': {'product': 'other'},
    'unknown protocol': {'protocol': 'v99'},
    'unknown plan': {'plan': 'free-unlimited'},
    'empty id': {'id': ''},
    'zero company limit': {'maxCompanies': 0},
    'negative company limit': {'maxCompanies': -1},
    'floating limit': {'maxCompanies': 1.5},
    'string limit': {'maxCompanies': '2'},
    'past expiry': {'expiresAt': '2026-11-06T23:59:59Z'},
    'reversed interval': {'expiresAt': '2026-11-01T00:00:00Z'},
    'future issuance': {'issuedAt': '2026-11-08T00:00:00Z'},
  };
  for (final entry in cases.entries) {
    test('rejects signed ${entry.key}', () async {
      await expectLater(
        ProductLicense.verify(
          await signed({...payload(), ...entry.value}),
          'test-workspace',
          trust,
          now,
        ),
        throwsFormatException,
      );
    });
  }
  test('signature tampering rejects', () async {
    final e = jsonDecode(await signed(payload())) as Map<String, dynamic>;
    e['payload'] = base64Encode(
      utf8.encode(jsonEncode({...payload(), 'maxCompanies': 100})),
    );
    await expectLater(
      ProductLicense.verify(jsonEncode(e), 'test-workspace', trust, now),
      throwsFormatException,
    );
  });
  test('wrong issuer key rejects', () async {
    final other = await Ed25519().newKeyPair();
    await expectLater(
      ProductLicense.verify(await signed(payload()), 'test-workspace', {
        'keyId': 'test-only',
        'publicKeyBase64': base64Encode((await other.extractPublicKey()).bytes),
      }, now),
      throwsFormatException,
    );
  });
  test('unknown key id rejects', () async {
    await expectLater(
      ProductLicense.verify(await signed(payload()), 'test-workspace', {
        ...trust,
        'keyId': 'other',
      }, now),
      throwsFormatException,
    );
  });
  test('oversized file rejects without decoding', () async {
    await expectLater(
      ProductLicense.verify('x' * 20001, 'test-workspace', trust, now),
      throwsFormatException,
    );
  });
  test('missing activation permits first company only', () {
    final p = ProductCompanyPermit(null, null);
    expect(() => p.check(_NoDatabase(null), 0), returnsNormally);
    expect(
      () => p.check(_NoDatabase(null), 1),
      throwsA(isA<ProductUpgradeRequired>()),
    );
  });
  test(
    'trial limit blocks additional company without touching existing data',
    () {
      final p = ProductCompanyPermit(
        'signed',
        ProductLicense('id', 'test-workspace', DateTime.utc(2099), 1, 'trial'),
      );
      expect(
        () => p.check(_NoDatabase('signed'), 1),
        throwsA(isA<ProductUpgradeRequired>()),
      );
    },
  );
  test('renewed multi-company license permits below limit', () {
    final p = ProductCompanyPermit(
      'signed',
      ProductLicense(
        'id',
        'test-workspace',
        DateTime.utc(2099),
        3,
        'subscription',
      ),
    );
    expect(() => p.check(_NoDatabase('signed'), 2), returnsNormally);
  });
  test('license change between check and transaction blocks mutation', () {
    final p = ProductCompanyPermit(
      'old',
      ProductLicense(
        'id',
        'test-workspace',
        DateTime.utc(2099),
        3,
        'subscription',
      ),
    );
    expect(
      () => p.check(_NoDatabase('new'), 1),
      throwsA(isA<ProductUpgradeRequired>()),
    );
  });
  test('expired cached entitlement cannot allow creation', () {
    final p = ProductCompanyPermit(
      'signed',
      ProductLicense(
        'id',
        'test-workspace',
        DateTime.utc(2020),
        3,
        'subscription',
      ),
    );
    expect(
      () => p.check(_NoDatabase('signed'), 1),
      throwsA(isA<ProductUpgradeRequired>()),
    );
  });
}

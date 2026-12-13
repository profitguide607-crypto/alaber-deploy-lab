import 'dart:convert';

import 'package:cryptography/cryptography.dart';

/// Signed entitlement only. This is NOT app signing, authentication or a clock.
class ProductLicense {
  const ProductLicense(
    this.id,
    this.workspace,
    this.expires,
    this.maxCompanies,
    this.plan,
  );
  final String id, workspace, plan;
  final DateTime expires;
  final int maxCompanies;
  bool validAt(DateTime utc) => utc.isBefore(expires);
  static const protocol = 'alaber-license-v1';
  static Future<ProductLicense> verify(
    String document,
    String expectedWorkspace,
    Map<String, dynamic> trust,
    DateTime now,
  ) async {
    if (document.length > 20000 || expectedWorkspace.isEmpty) {
      throw const FormatException('license_invalid');
    }
    final envelope = jsonDecode(document);
    if (envelope is! Map ||
        envelope.length != 3 ||
        envelope['keyId'] != trust['keyId'] ||
        envelope['payload'] is! String ||
        envelope['signature'] is! String) {
      throw const FormatException('license_invalid');
    }
    final payload = base64Decode(envelope['payload']);
    final signature = base64Decode(envelope['signature']);
    final key = SimplePublicKey(
      base64Decode(trust['publicKeyBase64']),
      type: KeyPairType.ed25519,
    );
    if (!await Ed25519().verify(
      payload,
      signature: Signature(signature, publicKey: key),
    )) {
      throw const FormatException('license_signature_invalid');
    }
    final row = jsonDecode(utf8.decode(payload));
    if (row is! Map ||
        row['protocol'] != protocol ||
        row['product'] != 'alaber-b2b' ||
        row['workspace'] != expectedWorkspace ||
        row['id'] is! String ||
        row['id'].isEmpty ||
        row['id'].length > 128 ||
        row['maxCompanies'] is! int ||
        row['maxCompanies'] < 1 ||
        row['maxCompanies'] > 1000000 ||
        !['trial', 'subscription', 'owner'].contains(row['plan'])) {
      throw const FormatException('license_scope_invalid');
    }
    final issued = DateTime.parse(row['issuedAt']).toUtc(),
        expires = DateTime.parse(row['expiresAt']).toUtc();
    if (!expires.isAfter(issued) ||
        issued.isAfter(now.toUtc().add(const Duration(minutes: 5))) ||
        !now.toUtc().isBefore(expires)) {
      throw const FormatException('license_expired_or_clock_invalid');
    }
    return ProductLicense(
      row['id'],
      expectedWorkspace,
      expires,
      row['maxCompanies'],
      row['plan'],
    );
  }
}

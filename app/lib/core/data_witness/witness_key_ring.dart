import 'dart:convert';

import 'package:crypto/crypto.dart' as h;
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'witness_codec.dart';

/// A single purpose-bound envelope. No session/media/accounting/chat key APIs,
/// fallback, automatic provisioning, recovery, export or environment defaults.
/// Trusted enrollment pins MUST be supplied out of band, not read from this blob.
class WitnessKeyRing {
  WitnessKeyRing._(this.scope, this.signing, this.data, this.audit);
  final String scope;
  final SimpleKeyPair signing;
  final List<int> data, audit;
  static const roles = ['device-signing', 'client-data', 'client-audit'];
  static String fingerprint(List<int> v) => h.sha256.convert(v).toString();
  static Future<WitnessKeyRing> load({
    required String scope,
    required Map<String, String> pins,
    required Set<String> forbiddenFingerprints,
    FlutterSecureStorage storage = const FlutterSecureStorage(),
  }) async {
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(scope)) witnessFail();
    final text = await storage.read(key: 'alaber.data_witness.keys.v1.$scope');
    if (text == null || text.length > 1024) witnessFail();
    return fromEnvelope(
      jsonDecode(text) as Map<String, dynamic>,
      scope: scope,
      pins: pins,
      forbiddenFingerprints: forbiddenFingerprints,
    );
  }

  static Future<WitnessKeyRing> fromEnvelope(
    Map<String, dynamic> raw, {
    required String scope,
    required Map<String, String> pins,
    required Set<String> forbiddenFingerprints,
  }) async {
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(scope) ||
        raw.length != 3 ||
        raw['format'] != 'data-witness-keys-v1' ||
        raw['scope'] != scope ||
        forbiddenFingerprints.length < 2 ||
        pins.length != 3) {
      witnessFail();
    }
    final values = Map<String, dynamic>.from(raw['roles'] as Map);
    if (values.length != 3 || !roles.every(values.containsKey)) witnessFail();
    final material = <List<int>>[];
    for (final role in roles) {
      if (values[role] is! String) witnessFail();
      final bytes = witnessDecode(values[role] as String),
          id = fingerprint(bytes);
      if (bytes.length != 32 ||
          id != pins[role] ||
          forbiddenFingerprints.contains(id) ||
          material.any((m) => fingerprint(m) == id)) {
        witnessFail();
      }
      material.add(bytes);
    }
    return WitnessKeyRing._(
      scope,
      await Ed25519().newKeyPairFromSeed(material[0]),
      List.unmodifiable(material[1]),
      List.unmodifiable(material[2]),
    );
  }
}

// Isolated cryptographic test vectors. Never uses real hardware/credentials/network.
import 'dart:convert';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/session/device_identity_keys.dart';
import 'package:app/core/session/device_identity_trust.dart';
import 'package:app/core/session/device_identity_service.dart';

List<int> derInteger(BigInt value) {
  var hex = value.toRadixString(16);
  if (hex.length.isOdd) hex = '0$hex';
  final bytes = [
    for (var i = 0; i < hex.length; i += 2)
      int.parse(hex.substring(i, i + 2), radix: 16),
  ];
  if (bytes.first >= 128) bytes.insert(0, 0);
  return [2, bytes.length, ...bytes];
}

String signVector(BigInt secret, String message) {
  final curve = ECDomainParameters('prime256v1');
  final signer = ECDSASigner(
    SHA256Digest(),
    HMac(SHA256Digest(), 64),
  )..init(true, PrivateKeyParameter<ECPrivateKey>(ECPrivateKey(secret, curve)));
  final proof = signer.generateSignature(
    Uint8List.fromList(utf8.encode(message)),
  ) as ECSignature;
  final encoded = [...derInteger(proof.r), ...derInteger(proof.s)];
  return base64Encode([0x30, encoded.length, ...encoded]);
}

String publicVector(BigInt secret) {
  final curve = ECDomainParameters('prime256v1');
  final point = (curve.G * secret)!;
  const prefix = '3059301306072a8648ce3d020106082a8648ce3d030107034200';
  return base64Encode([
    for (var i = 0; i < prefix.length; i += 2)
      int.parse(prefix.substring(i, i + 2), radix: 16),
    ...point.getEncoded(false),
  ]);
}

class TestDeviceKeys implements IdentityDeviceKeys {
  final secrets = <String, BigInt>{};
  final messages = <String>[];
  int created = 0, deleted = 0;
  bool hardware = true, reject = false, replay = false;
  String? previous;
  Future<void> Function()? afterSign;
  @override
  Future<IdentityDeviceKey> create(String keyId) async {
    created++;
    final scalar = BigInt.from(created + 10);
    secrets[keyId] = scalar;
    return IdentityDeviceKey(
      keyId,
      publicVector(scalar),
      hardwareBacked: hardware,
    );
  }

  @override
  Future<String> sign(String keyId, String publicKey, String message) async {
    messages.add(message);
    if (reject || !secrets.containsKey(keyId)) {
      throw StateError('test_auth_cancelled');
    }
    final signature = replay && previous != null
        ? previous!
        : signVector(secrets[keyId]!, message);
    previous = signature;
    await afterSign?.call();
    return signature;
  }

  @override
  Future<void> delete(String keyId) async {
    deleted++;
    secrets.remove(keyId);
  }
}

class TestIdentityTrust implements IdentityTrustStore {
  final pins = <String, String>{};
  bool failBefore = false, failAfter = false;
  Future<void> Function()? afterWrite;
  @override
  Future<String?> read(String account) async => pins[account];
  @override
  Future<void> write(String account, String pin) async {
    if (failBefore) throw StateError('test_secure_store_unavailable');
    pins[account] = pin;
    await afterWrite?.call();
    if (failAfter) throw StateError('test_write_ack_lost');
  }
}

class IdentityFixture {
  final raw = sqlite3.openInMemory();
  late final db = LocalDatabase.inMemoryForTest(raw);
  late final store = LocalEntityStore(db);
  final keys = TestDeviceKeys();
  final trust = TestIdentityTrust();
  bool current = true;
  DateTime time = DateTime.utc(2026, 11, 17);
  late final service = DeviceIdentityService(
    db,
    keys,
    trust,
    () => current,
    clock: () => time,
  );
  Future<IdentityEnrollment> enroll({
    String phone = '+967777123456',
    bool duplicate = false,
  }) => service.enroll(
    name: 'Public identity vector',
    contact: phone,
    allowDuplicateContact: duplicate,
  );
  void close() => db.close();
}

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class IdentityTrustStore {
  Future<String?> read(String accountId);
  Future<void> write(String accountId, String binding);
}

class SecureIdentityTrustStore implements IdentityTrustStore {
  const SecureIdentityTrustStore();
  static const storage = FlutterSecureStorage();
  static String key(String account) =>
      'alaber.device_identity.trust.v1.$account';
  @override
  Future<String?> read(String accountId) => storage.read(key: key(accountId));
  @override
  Future<void> write(String accountId, String binding) =>
      storage.write(key: key(accountId), value: binding);
}

import 'dart:convert';
import 'dart:js_interop';

import 'device_identity_keys.dart';
import 'device_identity_crypto.dart';

@JS('alaberIdentityWeb.create')
external JSPromise<JSString> _create(JSString key);
@JS('alaberIdentityWeb.sign')
external JSPromise<JSString> _sign(
  JSString key,
  JSString publicKey,
  JSString message,
);
@JS('alaberIdentityWeb.remove')
external void _remove(JSString key);

IdentityDeviceKeys createKeys() => const BrowserIdentityKeys();

class BrowserIdentityKeys implements IdentityDeviceKeys {
  const BrowserIdentityKeys();
  @override
  Future<IdentityDeviceKey> create(String id) async {
    final record = jsonDecode((await _create(id.toJS).toDart).toDart);
    if (record is! Map ||
        record['keyId'] != id ||
        record['publicKey'] is! String) {
      identityFail();
    }
    identityPublicKey(record['publicKey'] as String);
    return IdentityDeviceKey(
      id,
      record['publicKey'] as String,
      hardwareBacked: false,
      kind: 'webauthn-uv',
    );
  }

  @override
  Future<String> sign(String id, String key, String message) async {
    final proof = (await _sign(id.toJS, key.toJS, message.toJS).toDart).toDart;
    if (!identityVerify(key, message, proof)) {
      identityFail('device_identity_signature_invalid');
    }
    return proof;
  }

  @override
  Future<void> delete(String id) async {
    _remove(id.toJS);
  }
}

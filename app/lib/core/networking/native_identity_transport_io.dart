import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'native_identity_crypto.dart';

/// A narrowly scoped app-private transfer to the already pinned process. It
/// never uses configured/cloud API URLs, ambient bearers/cookies, redirects,
/// proxies, public launchProof as a credential, or returns an HTTP client.
Future<Map<String, dynamic>> transferNativeIdentity({
  required Uri endpoint,
  required String launchNonce,
  required String workspaceId,
  required Map<String, dynamic> payload,
  required void Function() assertCurrent,
}) async {
  assertCurrent();
  if (endpoint.scheme != 'http' ||
      endpoint.host != '127.0.0.1' ||
      endpoint.port < 1024 ||
      endpoint.port > 65535 ||
      endpoint.path != '/v1/' ||
      endpoint.userInfo.isNotEmpty ||
      endpoint.hasQuery ||
      endpoint.hasFragment ||
      !RegExp(r'^[a-f0-9]{64}$').hasMatch(launchNonce) ||
      !RegExp(r'^[a-f0-9]{64}$').hasMatch(workspaceId)) {
    throw StateError('native_identity_private_host_required');
  }
  final sealed = await sealNativeIdentityPayload(
    payload,
    launchNonce,
    workspaceId,
  );
  assertCurrent();
  final body = utf8.encode(jsonEncode(sealed));
  if (body.length > 1024 * 1024) {
    throw StateError('native_identity_transfer_batch_too_large');
  }
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 3)
    ..findProxy = (_) => 'DIRECT';
  Future<Map<String, dynamic>> read(HttpClientResponse response) async {
    final bytes = <int>[];
    await for (final chunk in response.timeout(const Duration(seconds: 10))) {
      assertCurrent();
      bytes.addAll(chunk);
      if (bytes.length > 16384) {
        throw StateError('native_identity_response_too_large');
      }
    }
    assertCurrent();
    final value = jsonDecode(utf8.decode(bytes));
    if (response.statusCode != 200 || value is! Map<String, dynamic>) {
      throw StateError('native_identity_result_unconfirmed');
    }
    return value;
  }

  try {
    final probe = await client
        .getUrl(endpoint.resolve('health'))
        .timeout(const Duration(seconds: 5));
    assertCurrent();
    probe.followRedirects = false;
    final health = await read(
      await probe.close().timeout(const Duration(seconds: 5)),
    );
    final native = health['nativeHost'];
    if (health['status'] != 'ok' ||
        native is! Map ||
        native['authorityReady'] != false ||
        native['launchProof'] !=
            sha256.convert(utf8.encode(launchNonce)).toString()) {
      throw StateError('native_identity_host_changed');
    }
    assertCurrent();
    final request = await client
        .postUrl(endpoint.resolve('native/identity/import'))
        .timeout(const Duration(seconds: 5));
    assertCurrent();
    request.followRedirects = false;
    request.headers.contentType = ContentType.json;
    request.headers.set('x-alaber-private-import', 'sealed-v1');
    request.headers.set('Cache-Control', 'no-store');
    request.contentLength = body.length;
    request.add(body);
    final result = await read(
      await request.close().timeout(const Duration(seconds: 15)),
    );
    assertCurrent();
    return openNativeIdentityReceipt(result, launchNonce, workspaceId);
  } catch (_) {
    // Request exceptions can embed URLs, raw responses or request internals.
    // The caller receives only uncertainty, never credentials or source bodies.
    throw StateError('native_identity_result_unconfirmed');
  } finally {
    client.close(force: true);
    body.fillRange(0, body.length, 0);
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import 'native_host_status.dart';
import 'native_identity_transport.dart';

/// The runtime lives in an APK-bundled, non-exported Android service process.
/// No executable download, no Termux, no promotion of local identity/authority.
class NativeAndroidHostProcess {
  NativeAndroidHostProcess({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('alaber/native_host');
  final MethodChannel _channel;
  bool _owned = false;
  ({Uri endpoint, String nonce, String workspace})? _identityChannel;

  Future<NativeHostStatus> start({
    required String manifestSha256,
    required String workspaceId,
  }) async {
    if (_owned) throw StateError('native_host_already_owned');
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(manifestSha256) ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(workspaceId)) {
      throw const FormatException('native_host_pin_or_workspace_invalid');
    }
    final nonce = List.generate(
      32,
      (_) => Random.secure().nextInt(256),
    ).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final proof = sha256.convert(utf8.encode(nonce)).toString();
    _owned = true;
    try {
      final value = await _channel
          .invokeMapMethod<String, dynamic>('start', {
            'manifestPin': manifestSha256,
            'workspaceId': workspaceId,
            'launchNonce': nonce,
          })
          .timeout(const Duration(seconds: 65));
      final endpoint = Uri.tryParse(value?['endpoint']?.toString() ?? '');
      if (value?['code'] != 'running_quarantined' ||
          value?['runtimeVerified'] != true ||
          value?['authorityReady'] != false ||
          value?['manifestPin'] != manifestSha256 ||
          value?['launchProof'] != proof ||
          value?['pid'] is! int ||
          (value!['pid'] as int) <= 0 ||
          endpoint == null ||
          endpoint.scheme != 'http' ||
          endpoint.host != '127.0.0.1' ||
          endpoint.port < 1024 ||
          endpoint.port > 65535 ||
          endpoint.path != '/v1/' ||
          endpoint.userInfo.isNotEmpty ||
          endpoint.hasQuery ||
          endpoint.hasFragment) {
        throw StateError('native_host_health_not_verified');
      }
      _identityChannel = (
        endpoint: endpoint,
        nonce: nonce,
        workspace: workspaceId,
      );
      return NativeHostStatus(
        'running_quarantined',
        endpoint: endpoint,
        pid: value['pid'] as int,
        runtimeVerified: true,
      );
    } catch (_) {
      // Do not release ownership if native termination cannot be confirmed.
      await stop();
      rethrow;
    }
  }

  Future<Map<String, dynamic>> importIdentity(
    Map<String, dynamic> payload, {
    required void Function() assertCurrent,
  }) async {
    assertCurrent();
    final channel = _identityChannel;
    if (!_owned || channel == null) {
      throw StateError('native_identity_host_unavailable');
    }
    void current() {
      assertCurrent();
      if (!_owned || !identical(channel, _identityChannel)) {
        throw StateError('native_identity_host_changed');
      }
    }

    return transferNativeIdentity(
      endpoint: channel.endpoint,
      launchNonce: channel.nonce,
      workspaceId: channel.workspace,
      payload: payload,
      assertCurrent: current,
    );
  }

  Future<void> stop() async {
    _identityChannel = null;
    if (!_owned) return;
    await _channel
        .invokeMethod<void>('stop')
        .timeout(const Duration(seconds: 15));
    _owned = false;
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:ui' show IsolateNameServer;

import 'package:crypto/crypto.dart';

import 'native_host_status.dart';
import 'native_host_android.dart';
import 'native_identity_transport.dart';

/// Launches only the manifest pinned at native-app build time. Never PATH,
/// npm, shell, downloaded-on-first-use code or the Flutter SQLite file.
class NativeHostProcess {
  final _android = NativeAndroidHostProcess();
  Process? _process;
  RandomAccessFile? _lock;
  ReceivePort? _reservation;
  String? _reservationName;
  ({Uri endpoint, String nonce, String workspace})? _identityChannel;
  bool _starting = false;
  bool _cancelled = false;
  Future<void> _transition = Future<void>.value();
  Future<T> _serial<T>(Future<T> Function() action) {
    final work = _transition.then((_) => action());
    _transition = work.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return work;
  }

  Future<NativeHostStatus> start({
    required String capsuleDirectory,
    required String manifestSha256,
    required String dataDirectory,
    required String workspaceId,
  }) => _serial(
    () => _start(
      capsuleDirectory: capsuleDirectory,
      manifestSha256: manifestSha256,
      dataDirectory: dataDirectory,
      workspaceId: workspaceId,
    ),
  );
  Future<NativeHostStatus> _start({
    required String capsuleDirectory,
    required String manifestSha256,
    required String dataDirectory,
    required String workspaceId,
  }) async {
    if (Platform.isAndroid) {
      return _android.start(
        manifestSha256: manifestSha256,
        workspaceId: workspaceId,
      );
    }
    if (!(Platform.isLinux || Platform.isWindows || Platform.isMacOS)) {
      return const NativeHostStatus('unsupported_platform');
    }
    if (_starting || _process != null || _lock != null) {
      throw StateError('native_host_already_owned');
    }
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(manifestSha256) ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(workspaceId)) {
      throw const FormatException('native_host_pin_or_workspace_invalid');
    }
    _starting = true;
    _cancelled = false;
    try {
      final root = Directory(capsuleDirectory).absolute;
      if (await root.resolveSymbolicLinks() != root.path) {
        throw StateError('native_host_capsule_symlink');
      }
      final bytes = await File('${root.path}/host-manifest.json').readAsBytes();
      if (sha256.convert(bytes).toString() != manifestSha256) {
        throw StateError('native_host_manifest_integrity_failed');
      }
      final manifest = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      final runtime = manifest['runtime'] as Map;
      if (manifest['schema'] != 1 ||
          runtime['platform'] !=
              (Platform.isWindows ? 'win32' : Platform.operatingSystem) ||
          manifest['runtimeIncluded'] != true ||
          manifest['dependenciesIncluded'] != true ||
          manifest['authorityReady'] != false) {
        throw StateError('native_host_platform_mismatch');
      }
      final files = manifest['files'] as Map<String, dynamic>;
      for (final entry in files.entries) {
        if (entry.key.startsWith('/') ||
            entry.key.contains('\\') ||
            entry.key.split('/').any((p) => p == '..' || p.isEmpty)) {
          throw StateError('native_host_unsafe_manifest_path');
        }
        final file = File('${root.path}/${entry.key}');
        if (await file.resolveSymbolicLinks() != file.absolute.path ||
            await file.length() != entry.value['bytes'] ||
            (await sha256.bind(file.openRead()).first).toString() !=
                entry.value['sha256']) {
          throw StateError('native_host_file_integrity_failed');
        }
      }
      final node = manifest['nodeExecutable'] as String;
      final script = manifest['entrypoint'] as String;
      if (!files.containsKey(node) || !files.containsKey(script)) {
        throw StateError('native_host_entry_not_pinned');
      }
      if (_cancelled) throw StateError('native_host_launch_cancelled');
      final data = Directory(dataDirectory).absolute;
      await data.create(recursive: true);
      if (await data.resolveSymbolicLinks() != data.path) {
        throw StateError('native_host_workspace_symlink');
      }
      final reservationName = 'alaber.native-host.$workspaceId';
      final port = ReceivePort();
      if (!IsolateNameServer.registerPortWithName(
        port.sendPort,
        reservationName,
      )) {
        port.close();
        throw StateError('native_host_workspace_owned');
      }
      _reservation = port;
      _reservationName = reservationName;
      _lock = await File('${data.path}/host.workspace.lock')
          .open(mode: FileMode.append);
      _lock!.lockSync(FileLock.exclusive);
      final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final listenPort = socket.port;
      await socket.close();
      final nonce = List.generate(
        32,
        (_) => Random.secure().nextInt(256),
      ).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      final proof = sha256.convert(utf8.encode(nonce)).toString();
      final child = await Process.start(
        '${root.path}/$node',
        [script],
        workingDirectory: root.path,
        includeParentEnvironment: false,
        environment: {
          if (Platform.isWindows && Platform.environment['SystemRoot'] != null)
            'SystemRoot': Platform.environment['SystemRoot']!,
          'PATH': root.path,
        },
        runInShell: false,
      );
      _process = child;
      // Never publish stdout/stderr (could include paths/credentials). Drain to
      // avoid pipe deadlock. The UI only receives redacted state codes.
      unawaited(child.stdout.drain<void>());
      unawaited(child.stderr.drain<void>());
      child.stdin.writeln(
        jsonEncode({
          'schema': 1,
          'launchNonce': nonce,
          'port': listenPort,
          'dataDirectory': data.path,
          'workspaceId': workspaceId,
        }),
      );
      await child.stdin.flush();
      final endpoint = Uri.parse('http://127.0.0.1:$listenPort/v1/health');
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 1);
      try {
        for (var attempt = 0; attempt < 100; attempt++) {
          if (_cancelled) throw StateError('native_host_launch_cancelled');
          try {
            final request = await client.getUrl(endpoint);
            request.followRedirects = false;
            final response = await request.close().timeout(
              const Duration(seconds: 1),
            );
            final body = await response.transform(utf8.decoder).join();
            final health = jsonDecode(body) as Map;
            final native = health['nativeHost'] as Map?;
            if (response.statusCode == 200 &&
                health['status'] == 'ok' &&
                native?['launchProof'] == proof &&
                native?['authorityReady'] == false) {
              _identityChannel = (
                endpoint: endpoint.resolve('./'),
                nonce: nonce,
                workspace: workspaceId,
              );
              return NativeHostStatus(
                'running_quarantined',
                endpoint: endpoint.resolve('./'),
                pid: child.pid,
                runtimeVerified: true,
              );
            }
          } catch (_) {
            /* not ready; bounded retry, never another server */
          }
          await Future<void>.delayed(const Duration(milliseconds: 150));
        }
        throw StateError('native_host_health_not_verified');
      } finally {
        client.close(force: true);
      }
    } catch (_) {
      await _stop();
      rethrow;
    } finally {
      _starting = false;
    }
  }

  Future<Map<String, dynamic>> importIdentity(
    Map<String, dynamic> payload, {
    required void Function() assertCurrent,
  }) => _serial(() async {
    assertCurrent();
    if (Platform.isAndroid) {
      return _android.importIdentity(payload, assertCurrent: assertCurrent);
    }
    final channel = _identityChannel;
    if (channel == null || _process == null || _cancelled) {
      throw StateError('native_identity_host_unavailable');
    }
    void current() {
      assertCurrent();
      if (!identical(_identityChannel, channel) ||
          _process == null ||
          _cancelled) {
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
  });

  Future<void> stop() => _serial(_stop);
  Future<void> _stop() async {
    _identityChannel = null;
    if (Platform.isAndroid) {
      await _android.stop();
      return;
    }
    _cancelled = true;
    final child = _process;
    if (child != null) {
      await child.stdin.close();
      try {
        await child.exitCode.timeout(const Duration(seconds: 8));
      } on TimeoutException {
        child.kill();
        try {
          await child.exitCode.timeout(const Duration(seconds: 3));
        } on TimeoutException {
          child.kill(ProcessSignal.sigkill);
          await child.exitCode.timeout(const Duration(seconds: 3));
        }
      }
      _process = null;
    }
    // Release ownership only after the child is confirmed stopped.
    await _lock?.close();
    _lock = null;
    final name = _reservationName;
    if (name != null) IsolateNameServer.removePortNameMapping(name);
    _reservation?.close();
    _reservation = null;
    _reservationName = null;
  }
}

import 'dart:convert';
import 'dart:io';

import 'package:app/core/networking/native_host_process.dart';
import 'package:app/core/networking/device_pairing.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

// Real loopback only for this process integration probe; do not alter app TLS.
class _NativeLoopbackProbe extends HttpOverrides {}

const capsule = String.fromEnvironment('NATIVE_HOST_TEST_CAPSULE');
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('device credentials cannot cross authority, account or company', () {
    final record = jsonEncode({
      'authority': 'https://example.invalid/v1',
      'userId': 'u',
      'companyId': 'c',
      'programId': 'p',
      'deviceId': 'device-1',
      'token': 'A' * 43,
    });
    final paired = PairedDevice.parse(
      record,
      authority: 'https://example.invalid/v1',
      userId: 'u',
      companyId: 'c',
    );
    expect(paired.headers['X-Alaber-Device'], 'device-1');
    for (final scope in [
      ['https://other.invalid/v1', 'u', 'c'],
      ['https://example.invalid/v1', 'other', 'c'],
      ['https://example.invalid/v1', 'u', 'other'],
    ]) {
      expect(
        () => PairedDevice.parse(
          record,
          authority: scope[0],
          userId: scope[1],
          companyId: scope[2],
        ),
        throwsFormatException,
      );
    }
  });
  test(
    'actual bundled Node boots private schema, blocks business and stops',
    () => HttpOverrides.runWithHttpOverrides(() async {
      final dir = await Directory.systemTemp.createTemp(
        'alaber-native-metadata-',
      );
      final process = NativeHostProcess();
      final manifest = await File('$capsule/host-manifest.json').readAsBytes();
      final pin = sha256.convert(manifest).toString();
      try {
        final state = await process.start(
          capsuleDirectory: capsule,
          manifestSha256: pin,
          dataDirectory: dir.path,
          workspaceId: 'b' * 64,
        );
        expect(state.running, isTrue);
        expect(state.runtimeVerified, isTrue);
        expect(state.authorityReady, isFalse);
        final http = HttpClient();
        try {
          final response = await (await http.getUrl(
            state.endpoint!.resolve('sync/pull'),
          )).close();
          expect(response.statusCode, 423);
          final body =
              jsonDecode(await response.transform(utf8.decoder).join()) as Map;
          expect(body['code'], 'embedded_authority_binding_required');
        } finally {
          http.close(force: true);
        }
        await process.stop();
        final http2 = HttpClient()
          ..connectionTimeout = const Duration(seconds: 1);
        try {
          await expectLater(
            http2.getUrl(state.endpoint!.resolve('health')),
            throwsA(isA<SocketException>()),
          );
        } finally {
          http2.close(force: true);
        }
        final binding = jsonDecode(
          await File('${dir.path}/workspace-binding.json').readAsString(),
        ) as Map;
        expect(binding['authorityAccepted'], isFalse);
        expect(await File('${dir.path}/authority.sqlite').exists(), isTrue);
        // Existing data must not be rebound to a different workspace on restart.
        await expectLater(
          process.start(
            capsuleDirectory: capsule,
            manifestSha256: pin,
            dataDirectory: dir.path,
            workspaceId: 'c' * 64,
          ),
          throwsStateError,
        );
      } finally {
        await process.stop();
        await dir.delete(recursive: true);
      }
    }, _NativeLoopbackProbe()),
    skip: capsule.isEmpty,
    timeout: const Timeout(Duration(minutes: 2)),
  );
  test(
    'manifest tampering fails before any process or data directory is created',
    () async {
      final process = NativeHostProcess();
      final target =
          '${Directory.systemTemp.path}/alaber-should-not-exist-native-test';
      await expectLater(
        process.start(
          capsuleDirectory: capsule,
          manifestSha256: '0' * 64,
          dataDirectory: target,
          workspaceId: 'd' * 64,
        ),
        throwsStateError,
      );
      expect(await Directory(target).exists(), isFalse);
      await process.stop();
    },
    skip: capsule.isEmpty,
  );
}

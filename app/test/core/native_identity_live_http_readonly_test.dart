import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:app/core/networking/native_identity_transport.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import 'native_identity_test_support.dart';
import 'native_definition_test_support.dart';
import 'native_cost_center_test_support.dart';
import 'workspace_scope_test_support.dart';

class _RealNativeHttp extends HttpOverrides {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final enabled =
      Platform.environment['ALABER_RUN_NATIVE_IDENTITY_HTTP'] == '1';
  Future<T> real<T>(Future<T> Function() work) => HttpOverrides.runZoned(
    work,
    createHttpClient: (context) => _RealNativeHttp().createHttpClient(context),
  );
  for (final withCostCenters in [false, true]) {
    test(
      'real Dart encrypted transfer to actual native entry imports existing IDs and replays once while auth stays quarantined${withCostCenters ? ' with cost centers' : ''}',
      () async {
        final definitions = NativeDefinitionFixture();
        final x = definitions.native;
        Process? host;
        Directory? data;
        StreamSubscription<List<int>>? stderr, stdout;
        try {
          await definitions.initialize();
          if (withCostCenters) seedNativeCostCenters(definitions);
          final review = await x.service.preview(scopePassword);
          await x.service.confirm(review);
          final payload = x.process.requests.single;
          final nonce = List.generate(
            32,
            (_) =>
                Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
          ).join();
          data = await Directory.systemTemp.createTemp(
            'alaber-native-identity-only-',
          );
          final socket = await ServerSocket.bind(
            InternetAddress.loopbackIPv4,
            0,
          );
          final port = socket.port;
          await socket.close();
          host = await Process.start(
            'node',
            ['scripts/native-host-entry.mjs'],
            workingDirectory: '${Directory.current.parent.path}/server',
            includeParentEnvironment: false,
            environment: {
              'PATH': Platform.environment['PATH'] ?? '/usr/bin:/bin',
            },
          );
          stdout = host.stdout.listen((_) {});
          stderr = host.stderr.listen((_) {});
          host.stdin.writeln(
            jsonEncode({
              'schema': 1,
              'launchNonce': nonce,
              'port': port,
              'dataDirectory': data.path,
              'workspaceId': review.workspaceId,
            }),
          );
          await host.stdin.flush();
          final endpoint = Uri.parse('http://127.0.0.1:$port/v1/');
          final probe = _RealNativeHttp().createHttpClient(null)
            ..connectionTimeout = const Duration(seconds: 1);
          try {
            var ready = false;
            for (var i = 0; i < 80 && !ready; i++) {
              try {
                final response = await (await probe.getUrl(
                  endpoint.resolve('health'),
                )).close();
                final value = jsonDecode(
                  await response.transform(utf8.decoder).join(),
                );
                ready =
                    response.statusCode == 200 &&
                    value['nativeHost']?['launchProof'] ==
                        sha256.convert(utf8.encode(nonce)).toString();
              } catch (_) {}
              if (!ready) {
                await Future<void>.delayed(const Duration(milliseconds: 150));
              }
            }
            expect(ready, true);
          } finally {
            probe.close(force: true);
          }
          final first = await real(
            () => transferNativeIdentity(
              endpoint: endpoint,
              launchNonce: nonce,
              workspaceId: review.workspaceId,
              payload: payload,
              assertCurrent: () {},
            ),
          );
          expect(first['identity_imported'], true);
          expect(first['owner_user_id'], review.ownerId);
          expect(first['imported_users'], 1);
          expect(first['grants_permissions'], false);
          expect(first['authority_activated'], false);
          final second = await real(
            () => transferNativeIdentity(
              endpoint: endpoint,
              launchNonce: nonce,
              workspaceId: review.workspaceId,
              payload: payload,
              assertCurrent: () {},
            ),
          );
          expect(second, first);
          x.process.respond = (command, current) => real(
            () => transferNativeIdentity(
              endpoint: endpoint,
              launchNonce: nonce,
              workspaceId: review.workspaceId,
              payload: command,
              assertCurrent: current,
            ),
          );
          final definitionReview = await definitions.preview();
          final imported = await x.service.confirm(definitionReview);
          expect(imported['definitions_imported'], true);
          expect(imported['imported_companies'], 1);
          expect(imported['imported_accounts'], 2);
          expect(imported['imported_warehouses'], 1);
          expect(imported['imported_currency_support'], 4);
          expect(imported['imported_cost_centers'], withCostCenters ? 2 : null);
          expect(imported['authority_activated'], false);
          final definitionRetry = await definitions.preview();
          expect(await x.service.confirm(definitionRetry), imported);
          final permissionReview = await x.service.preview(
            scopePassword,
            definitionMapping: definitions.mapping,
            permissionsOnly: true,
          );
          final permissions = await x.service.confirm(permissionReview);
          expect(permissions['permissions_imported'], true);
          expect(permissions['grants_permissions'], true);
          expect(permissions['authority_activated'], false);
          expect(permissions['business_data_imported'], false);
          expect(permissions['imported_scope_count'], 1);
          expect(
            permissions['imported_permission_rows'],
            permissionReview.permissions!.permissionRows,
          );
          final permissionRetry = await x.service.preview(
            scopePassword,
            definitionMapping: definitions.mapping,
            permissionsOnly: true,
          );
          expect(await x.service.confirm(permissionRetry), permissions);
          final client = _RealNativeHttp().createHttpClient(null);
          try {
            final login = await client.postUrl(endpoint.resolve('auth/login'));
            login.headers.contentType = ContentType.json;
            login.write(
              jsonEncode({
                'identifier': localScopeEmail,
                'password': scopePassword,
              }),
            );
            final response = await login.close();
            expect(response.statusCode, 423);
            await response.drain<void>();
          } finally {
            client.close(force: true);
          }
          final file = File('${data.path}/authority.sqlite');
          expect(await file.exists(), true);
          expect(await file.length(), greaterThan(0));
          expect(x.scope.f.db.pendingSyncCount(), 0);
          expect(x.scope.f.db.entityRecords('order'), isEmpty);
        } finally {
          if (host != null) {
            await host.stdin.close();
            try {
              await host.exitCode.timeout(const Duration(seconds: 8));
            } catch (_) {
              host.kill(ProcessSignal.sigkill);
              await host.exitCode;
            }
          }
          await stdout?.cancel();
          await stderr?.cancel();
          x.close();
          if (data != null) await data.delete(recursive: true);
        }
      },
      skip: enabled ? false : 'Opt-in native entry / temporary identity DB only; no business data or device acceptance',
    );
  }

  test('an imposter that copies the PUBLIC launchProof receives ciphertext only and cannot forge a receipt', () async {
    final x = NativeIdentityFixture();
    HttpServer? server;
    StreamSubscription<HttpRequest>? requests;
    try {
      await x.initialize();
      final review = await x.service.preview(scopePassword);
      await x.service.confirm(review);
      final nonce = 'b' * 64;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      String? captured;
      Map<String, String>? headers;
      requests = server.listen((request) async {
        request.response.headers.contentType = ContentType.json;
        if (request.uri.path.endsWith('/health')) {
          request.response.write(
            jsonEncode({
              'status': 'ok',
              'nativeHost': {
                'authorityReady': false,
                'launchProof': sha256.convert(utf8.encode(nonce)).toString(),
              },
            }),
          );
        } else {
          captured = await request
              .cast<List<int>>()
              .transform(utf8.decoder)
              .join();
          headers = {};
          request.headers.forEach((k, v) => headers![k] = v.join(','));
          request.response.write(
            jsonEncode({
              'protocol': 'native-identity-sealed-ack-v1',
              'receiptJson': '{}',
              'proof': '0' * 64,
            }),
          );
        }
        await request.response.close();
      });
      await expectLater(
        real(
          () => transferNativeIdentity(
            endpoint: Uri.parse('http://127.0.0.1:${server!.port}/v1/'),
            launchNonce: nonce,
            workspaceId: review.workspaceId,
            payload: x.process.requests.single,
            assertCurrent: () {},
          ),
        ),
        throwsStateError,
      );
      expect(captured, isNotNull);
      for (final value in [
        scopeCredential,
        scopePassword,
        localScopeEmail,
        nonce,
      ]) {
        expect(captured!.contains(value), false);
      }
      expect(headers!.values.any((v) => v.contains(nonce)), false);
      expect(headers!['x-alaber-launch-nonce'], isNull);
    } finally {
      await requests?.cancel();
      await server?.close(force: true);
      x.close();
    }
  });
}

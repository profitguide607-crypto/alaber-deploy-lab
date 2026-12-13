import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/sync/sync_providers.dart';
import 'package:dio/dio.dart';
import 'package:app/core/session/guest_authority_binding.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/core/session/session_storage.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/cart/guest_authority_bridge.dart';
import 'package:dio/io.dart';
import 'package:flutter_test/flutter_test.dart';

import 'guest_authority_test_support.dart';

// A real client factory only for this loopback test; never replace global IO.
class _LoopbackHttp extends HttpOverrides {}

// Opt-in actual Dart -> NestJS HTTP; NOT a hardware/deployed-web/business test.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final enabled = Platform.environment['ALABER_RUN_GUEST_LIVE_HTTP'] == '1';
  test(
    'real Dart owner-bound guest link rejects a token swap then replays one committed operation after expiry',
    () async {
      final f = GuestProbeFixture();
      Process? host;
      StreamSubscription<String>? output, errors;
      Completer<Map<String, dynamic>>? inspection;
      final ready = Completer<Map<String, dynamic>>();
      final expired = Completer<void>();
      try {
        await f.initialize();
        final secret = List.generate(
          48,
          (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
        ).join();
        host = await Process.start(
          'node',
          ['test/fixtures/guest-authority-transport-host.mjs'],
          workingDirectory: '${Directory.current.parent.path}/server',
          includeParentEnvironment: false,
          environment: {
            'PATH': Platform.environment['PATH'] ?? '/usr/bin:/bin',
            'NODE_ENV': 'test',
            'SQLITE_DATABASE_PATH': ':memory:',
            'AUTH_JWT_SECRET': secret,
            'EMBEDDED_HOST': 'false',
            'REQUIRE_PAIRED_DEVICES': 'true',
            'ALABER_GUEST_HTTP_PROBE': 'true',
            'ALABER_GUEST_ACCOUNT_LINKS_ENABLED': 'true',
          },
        );
        output = host.stdout
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .listen((line) {
              final message = Map<String, dynamic>.from(
                jsonDecode(line) as Map,
              );
              if (message['event'] == 'ready' && !ready.isCompleted) {
                ready.complete(message);
              }
              if (message['event'] == 'expired') {
                expired.complete();
              }
              if (message['event'] == 'inspection') {
                inspection?.complete(message);
              }
            });
        errors = host.stderr
            .transform(utf8.decoder)
            .listen((_) {}); // no test secrets/log dumps.
        final url =
            (await ready.future.timeout(const Duration(seconds: 20)))['url']
                as String;
        expect(Uri.parse(url).host, '127.0.0.1');
        Future<Map<String, dynamic>> inspect() {
          inspection = Completer<Map<String, dynamic>>();
          host!.stdin.writeln('inspect');
          return inspection!.future.timeout(const Duration(seconds: 10));
        }

        final before = await inspect();
        f.dio.options.baseUrl = url;
        f.dio.httpClientAdapter = IOHttpClientAdapter(
          createHttpClient: () => _LoopbackHttp().createHttpClient(null),
        );
        (f.container.read(
          networkSettingsProvider.notifier,
        ) as GuestProbeSettings).replace(
          f.container
              .read(networkSettingsProvider)
              .copyWith(cloudApiBaseUrl: url, apiBaseUrl: url),
        );
        const company = 'company-1', warehouse = 'warehouse-company1-main';
        f.store.put(
          type: 'company',
          id: company,
          payload: {'id': company, 'local_only': false, 'is_active': true},
        );
        f.store.put(
          type: 'warehouse',
          id: warehouse,
          payload: {'id': warehouse, 'company_id': company, 'is_active': true},
        );
        f.container.read(selectedCompanyProvider.notifier).select(company);
        f.container.read(selectedWarehouseProvider.notifier).select(warehouse);
        final principal = f.db.visitorPrincipalId();
        final bridge = f.container.read(guestAuthorityBridgeProvider);
        await bridge.prepare();
        await bridge.prepare();
        final afterPrepare = await inspect();
        expect(afterPrepare['guests'], 1);
        expect(afterPrepare['principals'], before['principals']);
        expect(f.storage.writes, 1);
        expect(f.db.visitorPrincipalId(), principal);
        final scope = GuestBindingScope(
          authority: url,
          principalId: principal,
          companyId: company,
          warehouseId: warehouse,
        );
        final binding = await f.storage.readGuestBinding(scope);
        expect(binding, isNotNull);
        expect(binding!.serverGuestId, isNot(principal));
        // Only identity registration, never a customer/order/financial fixture.
        final registered = (await f.dio.post<Map<String, dynamic>>(
          '/auth/register',
          data: {
            'phone': '+962791234569',
            'displayName': 'Cross runtime identity probe',
            'password': 'public-cross-runtime-vector-only',
          },
        )).data!;
        await f.storage.write(
          SessionTokens(
            authority: url,
            accessToken: registered['accessToken'] as String,
            refreshToken: registered['refreshToken'] as String,
          ),
        );
        final profile = (await f.dio.get<Map<String, dynamic>>('/auth/me'))
            .data!;
        (f.container.read(sessionProvider.notifier) as GuestProbeSession)
            .replace(SessionUser.fromJson(profile));
        final preview = await bridge.preview();
        expect(preview, {
          'guest_item_count': 0,
          'guest_order_count': 0,
          'linked': false,
          'phone_ownership_verified': false,
        });
        final after = await inspect();
        expect(after['migrations'], before['migrations']);
        expect(after['migrations'], greaterThanOrEqualTo(78));
        expect(after['counts'], {
          'orders': 0,
          'sales_invoices': 0,
          'journal_entries': 0,
          'guest_cart_items': 0,
          'guest_account_links': 0,
        });
        expect(f.db.entityRecords('session_user'), isEmpty);
        expect(f.db.pendingSyncCount(), 0);
        expect(f.db.visitorPrincipalId(), principal);
        final operation = await bridge.confirmLink(bridge.reviewedLink!);
        final keys = <String>[], bodies = <String>[];
        var dropped = false;
        f.dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (o, handler) {
              if (o.path == '/guest/link') {
                keys.add('${o.headers['Idempotency-Key']}');
                bodies.add(jsonEncode(o.data));
              }
              handler.next(o);
            },
            onResponse: (response, handler) {
              if (response.requestOptions.path == '/guest/link' && !dropped) {
                dropped = true;
                handler.reject(
                  DioException(
                    requestOptions: response.requestOptions,
                    type: DioExceptionType.connectionError,
                    error: 'test_ack_discarded_after_server_commit',
                  ),
                );
              } else {
                handler.next(response);
              }
            },
          ),
        );
        final engine = await f.container.read(syncEngineProvider.future);
        final originalTokens = f.storage.tokens;
        final second = (await f.dio.post<Map<String, dynamic>>(
          '/auth/register',
          data: {
            'phone': '+962791234570',
            'displayName': 'Second identity probe',
            'password': 'public-second-owner-vector-only',
          },
        )).data!;
        var swapAfterCapability = true;
        f.dio.interceptors.add(
          InterceptorsWrapper(
            onResponse: (response, handler) async {
              if (swapAfterCapability &&
                  response.requestOptions.path == '/guest/link/capabilities') {
                swapAfterCapability = false;
                await f.storage.write(
                  SessionTokens(
                    authority: url,
                    accessToken: second['accessToken'] as String,
                    refreshToken: second['refreshToken'] as String,
                  ),
                );
              }
              handler.next(response);
            },
          ),
        );
        final wrongOwner = await engine.runOnce(operationId: operation);
        expect(wrongOwner.failed, 1);
        expect(wrongOwner.pushed, 0);
        final rejected = await inspect();
        expect((rejected['counts'] as Map)['guest_account_links'], 0);
        expect(rejected['linkAudits'], 0);
        expect(bridge.linkProgress()?['server_linked'], false);
        f.storage.tokens = originalTokens;
        f.db.retrySyncOperation(
          operation,
        ); // test-only authorized-account restoration.
        final uncertain = await engine.runOnce(operationId: operation);
        expect(uncertain.failed, 1);
        expect(bridge.linkProgress()?['server_linked'], false);
        final committed = await inspect();
        expect((committed['counts'] as Map)['guest_account_links'], 1);
        expect(committed['linkAudits'], 1);
        host.stdin.writeln('expire-guest');
        await expired.future;
        final oldProof = jsonDecode(
          f.storage.records[scope.storageScope]!,
        ) as Map<String, dynamic>;
        oldProof['expiresAt'] = '2000-01-01T00:00:00.000Z';
        f.storage.records[scope.storageScope] = jsonEncode(oldProof);
        f.db.retrySyncOperation(
          operation,
        ); // test-only advancement of the same queue's retry deadline.
        final recovered = await engine.runOnce(operationId: operation);
        expect(recovered.pushed, 1);
        expect(keys, [operation, operation, operation]);
        expect(bodies.every((body) => body == bodies.first), true);
        expect(bridge.linkProgress()?['server_linked'], true);
        expect(f.db.syncOperation(operation)!['status'], 'applied');
        final finalState = await inspect();
        expect(finalState['counts'], {
          'orders': 0,
          'sales_invoices': 0,
          'journal_entries': 0,
          'guest_cart_items': 0,
          'guest_account_links': 1,
        });
        expect(finalState['linkAudits'], 1);
        expect(f.db.visitorPrincipalId(), principal);
        expect(f.db.entityRecords('session_user'), isEmpty);
        expect(f.db.pendingSyncCount(), 0);
      } finally {
        if (host != null) {
          host.stdin.writeln('stop');
          try {
            await host.exitCode.timeout(const Duration(seconds: 5));
          } on TimeoutException {
            host.kill(ProcessSignal.sigkill);
            await host.exitCode;
          }
        }
        await output?.cancel();
        await errors?.cancel();
        f.close();
      }
    },
    skip: enabled ? false : 'Opt-in real loopback HTTP; needs compiled server/dist and Node >=22.13',
    timeout: const Timeout(Duration(seconds: 60)),
  );
}

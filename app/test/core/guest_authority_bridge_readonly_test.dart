import 'dart:async';
import 'dart:convert';

import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/session/guest_authority_binding.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/core/session/session_storage.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/cart/guest_authority_bridge.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'guest_authority_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late GuestProbeFixture f;
  setUp(() async {
    f = GuestProbeFixture();
    await f.initialize();
  });
  tearDown(() => f.close());
  GuestAuthorityBridge bridge() =>
      f.container.read(guestAuthorityBridgeProvider);

  test('explicit prepare validates server scope and reuses the same guest credential', () async {
    expect(f.adapter.seen, isEmpty); // provider initialization never connects.
    final principal = f.db.visitorPrincipalId();
    await bridge().prepare();
    expect(f.storage.writes, 1);
    expect(f.adapter.seen.map((r) => '${r.method} ${r.path}'), [
      'POST /guest/sessions',
      'GET /guest/sessions',
    ]);
    final record = await f.storage.readGuestBinding(f.scope);
    expect(record?.serverGuestId, 'server-guest-1');
    await bridge().prepare();
    expect(f.storage.writes, 1);
    expect(f.adapter.seen.where((r) => r.method == 'POST'), hasLength(1));
    expect(f.db.visitorPrincipalId(), principal);
    expect(f.db.entityRecords('session_user'), isEmpty);
    expect(f.db.pendingSyncCount(), 0);
    expect(
      jsonEncode(
        f.raw
            .select('SELECT * FROM sync_metadata')
            .map((r) => Map<String, Object?>.from(r))
            .toList(),
      ),
      isNot(contains(guestPublicToken)),
    );
    expect(
      f.adapter.seen.every(
        (r) =>
            !r.followRedirects &&
            !r.headers.keys.any((k) => k.toLowerCase() == 'authorization'),
      ),
      true,
    );
  });

  test(
    'secure storage scope includes authority principal company and warehouse',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final secure = SecureSessionStorage();
      final binding = GuestAuthorityBinding.fromServer({
        'sessionToken': guestPublicToken,
        'guestSessionId': 'server-guest-1',
        'companyId': guestCompany,
        'warehouseId': guestWarehouse,
        'expiresAt': f.expiry,
      }, f.scope);
      await secure.writeGuestBinding(binding);
      expect((await secure.readGuestBinding(f.scope))?.token, guestPublicToken);
      for (final other in [
        GuestBindingScope(
          authority: 'https://other.invalid/v1',
          principalId: f.scope.principalId,
          companyId: guestCompany,
          warehouseId: guestWarehouse,
        ),
        GuestBindingScope(
          authority: guestIssuer,
          principalId: 'guest:other',
          companyId: guestCompany,
          warehouseId: guestWarehouse,
        ),
        GuestBindingScope(
          authority: guestIssuer,
          principalId: f.scope.principalId,
          companyId: 'other-company',
          warehouseId: guestWarehouse,
        ),
        GuestBindingScope(
          authority: guestIssuer,
          principalId: f.scope.principalId,
          companyId: guestCompany,
          warehouseId: 'other-warehouse',
        ),
      ]) {
        expect(await secure.readGuestBinding(other), isNull);
        expect(
          () => GuestAuthorityBinding.parse(binding.encode(), other),
          throwsFormatException,
        );
      }
      await secure.write(
        const SessionTokens(
          accessToken: 'public',
          refreshToken: 'public',
          authority: guestIssuer,
        ),
      );
      await secure.clear();
      expect(
        (await secure.readGuestBinding(f.scope))?.serverGuestId,
        'server-guest-1',
      );
      final all = await const FlutterSecureStorage().readAll();
      expect(all.keys.single, startsWith('alaber.guest_binding.v1.'));
      expect(all.keys.single, isNot(contains(f.scope.principalId)));
    },
  );

  for (final guard in [
    'offline',
    'local_company',
    'restore',
    'inactive_warehouse',
    'visitor_policy',
  ]) {
    test('prepare rejects $guard before any network or secure write', () async {
      if (guard == 'offline') {
        (f.container.read(
          networkSettingsProvider.notifier,
        ) as GuestProbeSettings).replace(
          f.container
              .read(networkSettingsProvider)
              .copyWith(mode: NetworkMode.offline),
        );
      } else if (guard == 'local_company') {
        f.store.put(
          type: 'company',
          id: guestCompany,
          payload: {'id': guestCompany, 'local_only': true},
        );
      } else if (guard == 'restore') {
        f.db.setSyncMetadata('restore_review_required', 'yes');
      } else if (guard == 'inactive_warehouse') {
        f.store.put(
          type: 'warehouse',
          id: guestWarehouse,
          payload: {
            'id': guestWarehouse,
            'company_id': guestCompany,
            'is_active': false,
          },
        );
      } else {
        f.store.put(
          type: 'visitor_policy',
          id: guestCompany,
          payload: {'is_active': false},
        );
      }
      await expectLater(bridge().prepare(), throwsStateError);
      expect(f.adapter.seen, isEmpty);
      expect(f.storage.writes, 0);
    });
  }

  for (final fault in [
    'wrong_scope',
    'wrong_id',
    'token',
    'expiry',
    'unsafe_http',
  ]) {
    test(
      'malformed server preparation $fault never persists credentials',
      () async {
        if (fault == 'unsafe_http') {
          (f.container.read(
            networkSettingsProvider.notifier,
          ) as GuestProbeSettings).replace(
            f.container
                .read(networkSettingsProvider)
                .copyWith(cloudApiBaseUrl: 'http://10.0.0.1/v1'),
          );
        } else {
          f.adapter.respond = (o) {
            final body = f.adapter.defaultBody(o);
            if (fault == 'wrong_scope') body['companyId'] = 'other-company';
            if (fault == 'wrong_id' && o.method == 'GET') {
              body['guestSessionId'] = 'other-guest';
            }
            if (fault == 'token') body['sessionToken'] = 'not-a-valid-token';
            if (fault == 'expiry') {
              body['expiresAt'] = '2000-01-01T00:00:00.000Z';
            }
            return f.adapter.jsonResponse(body);
          };
        }
        await expectLater(
          bridge().prepare(),
          fault == 'expiry' ? throwsStateError : throwsFormatException,
        );
        expect(f.storage.records, isEmpty);
        expect(f.storage.clears, 0);
      },
    );
  }

  test(
    'expired corrupt or revoked proof is retained and never silently rotated',
    () async {
      await bridge().prepare();
      final record = f.storage.records[f.scope.storageScope]!;
      f.adapter.seen.clear();
      f.storage.records[f.scope.storageScope] = '{broken';
      await expectLater(bridge().prepare(), throwsFormatException);
      expect(f.adapter.seen, isEmpty);
      final expired = jsonDecode(record) as Map<String, dynamic>;
      expired['expiresAt'] = '2000-01-01T00:00:00.000Z';
      f.storage.records[f.scope.storageScope] = jsonEncode(expired);
      await expectLater(bridge().prepare(), throwsStateError);
      expect(f.adapter.seen, isEmpty);
      f.storage.records[f.scope.storageScope] = record;
      f.adapter.respond = (o) => f.adapter.jsonResponse({
        'message': 'Guest session expired or invalid',
      }, 403);
      await expectLater(bridge().prepare(), throwsA(anything));
      expect(f.storage.records[f.scope.storageScope], record);
      expect(f.adapter.seen.every((r) => r.method == 'GET'), true);
      expect(f.storage.clears, 0);
    },
  );

  test('concurrent prepare cannot allocate duplicate credentials', () async {
    f.storage.readGate = Completer<void>();
    final pending = bridge().prepare();
    await Future<void>.delayed(Duration.zero);
    await expectLater(bridge().prepare(), throwsStateError);
    f.storage.readGate!.complete();
    await pending;
    expect(f.adapter.seen.where((r) => r.method == 'POST'), hasLength(1));
    expect(f.storage.writes, 1);
  });

  for (final change in [
    'warehouse',
    'session',
    'settings',
    'maintenance_generation',
  ]) {
    test(
      'delayed creation rejects changed $change before storing or returning success',
      () async {
        final entered = Completer<void>(), release = Completer<void>();
        f.adapter.respond = (o) async {
          entered.complete();
          await release.future;
          return f.adapter.jsonResponse(f.adapter.defaultBody(o));
        };
        final pending = bridge().prepare();
        final failure = expectLater(pending, throwsStateError);
        await entered.future;
        if (change == 'warehouse') {
          f.container
              .read(selectedWarehouseProvider.notifier)
              .select('different-warehouse');
        } else if (change == 'session') {
          f.account();
        } else if (change == 'settings') {
          (f.container.read(
            networkSettingsProvider.notifier,
          ) as GuestProbeSettings).replace(
            f.container
                .read(networkSettingsProvider)
                .copyWith(syncEnabled: true),
          );
        } else {
          final lease = f.db.beginMaintenance();
          f.db.endMaintenance(lease);
        }
        release.complete();
        await failure;
        expect(f.storage.records, isEmpty);
        expect(f.adapter.seen, hasLength(1));
      },
    );
  }

  test('server account preview is bounded read-only and never posts a link or uploads local data', () async {
    await bridge().prepare();
    f.account();
    f.adapter.seen.clear();
    final actor = f.actor;
    final result = await bridge().preview();
    expect(result, {
      'guest_item_count': 0,
      'guest_order_count': 0,
      'linked': false,
      'phone_ownership_verified': false,
    });
    expect(f.actor, same(actor));
    expect(f.adapter.seen.map((r) => r.path), [
      '/guest/sessions',
      '/auth/me',
      '/guest/link/preview',
    ]);
    expect(f.adapter.seen.every((r) => r.method == 'GET'), true);
    expect(f.adapter.seen.first.headers['Authorization'], isNull);
    expect(
      f.adapter.seen.last.headers['Authorization'],
      'Bearer public-account-vector',
    );
    expect(f.db.pendingSyncCount(), 0);
    expect(f.db.entityRecords('session_user'), isEmpty);
  });

  for (final bad in [
    'profile',
    'owner',
    'guest',
    'company',
    'warehouse',
    'revision',
    'grant',
    'count',
  ]) {
    test(
      'preview rejects $bad mismatch instead of upgrading a local account',
      () async {
        await bridge().prepare();
        f.account();
        f.adapter.seen.clear();
        f.adapter.respond = (o) {
          final body = f.adapter.defaultBody(o);
          if (bad == 'profile' && o.path == '/auth/me') {
            body['user'] = {'id': 'other-account', 'status': 'active'};
          }
          if (o.path == '/guest/link/preview') {
            if (bad == 'owner') body['owner_user_id'] = 'other-account';
            if (bad == 'guest') body['guest_session_id'] = 'other-guest';
            if (bad == 'company') body['company_id'] = 'other-company';
            if (bad == 'warehouse') body['warehouse_id'] = 'other-warehouse';
            if (bad == 'revision') body['guestRevision'] = 'bad';
            if (bad == 'grant') body['grants_permissions'] = true;
            if (bad == 'count') body['guest_order_count'] = -1;
          }
          return f.adapter.jsonResponse(body);
        };
        await expectLater(
          bridge().preview(),
          bad == 'profile' ? throwsStateError : throwsFormatException,
        );
        expect(f.actor?.id, 'existing-account-1');
        expect(f.storage.writes, 1);
        expect(f.adapter.seen.every((r) => r.method == 'GET'), true);
        if (bad == 'profile') {
          expect(
            f.adapter.seen.any((r) => r.path == '/guest/link/preview'),
            false,
          );
        }
      },
    );
  }

  test(
    'unverified local account and visitor cannot preview another account link',
    () async {
      await expectLater(bridge().preview(), throwsStateError);
      (f.container.read(sessionProvider.notifier) as GuestProbeSession).replace(
        const SessionUser(
          id: 'local-admin',
          email: '',
          isLocalOnly: true,
          isLocalAdmin: true,
        ),
      );
      await expectLater(bridge().preview(), throwsStateError);
      expect(f.adapter.seen, isEmpty);
    },
  );
}

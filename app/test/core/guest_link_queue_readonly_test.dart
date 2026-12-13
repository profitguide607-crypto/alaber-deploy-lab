import 'dart:convert';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/core/sync/guest_link_protocol.dart';
import 'package:app/core/sync/sync_providers.dart';
import 'package:app/features/cart/guest_authority_bridge.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:dio/dio.dart';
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
  Future<GuestLinkReview> review() async {
    await bridge().prepare();
    f.account();
    await bridge().preview();
    return bridge().reviewedLink!;
  }

  test('review is inert; explicit consent atomically queues one secret-free immutable command', () async {
    final checked = await review();
    expect(f.db.pendingSyncCount(), 0);
    expect(checked.cartLines, 0);
    final count = f.adapter.seen.length;
    final principal = f.db.visitorPrincipalId();
    final operation = await bridge().confirmLink(checked);
    final again = await bridge().confirmLink(checked);
    expect(again, operation);
    expect(f.adapter.seen.length, count);
    expect(f.db.pendingSyncCount(), 1);
    final row = f.db.syncOperation(operation)!;
    expect(f.db.pinnedSyncOperationVersion(row), 1);
    expect(row['entity_type'], GuestLinkProtocol.entity);
    expect(row['status'], 'pending');
    expect(f.db.entityRecords(GuestLinkProtocol.entity), hasLength(1));
    expect(f.db.entityRecords('sync_operation_evidence'), hasLength(1));
    for (final table in [
      'entity_records',
      'sync_operations',
      'sync_conflicts',
    ]) {
      final all = jsonEncode(
        f.raw
            .select('SELECT * FROM $table')
            .map((r) => Map<String, Object?>.from(r))
            .toList(),
      );
      expect(all, isNot(contains(guestPublicToken)));
      expect(all, isNot(contains('public-account-vector')));
    }
    expect(f.db.visitorPrincipalId(), principal);
    expect(f.db.entityRecords('session_user'), isEmpty);
    expect(bridge().linkProgress()?['server_linked'], false);
  });

  for (final change in [
    'warehouse',
    'account',
    'settings',
    'maintenance',
    'local_company',
  ]) {
    test('review consent rejects changed $change without queueing', () async {
      final checked = await review();
      if (change == 'warehouse') {
        f.container
            .read(selectedWarehouseProvider.notifier)
            .select('another-warehouse');
      } else if (change == 'account') {
        (f.container.read(sessionProvider.notifier) as GuestProbeSession)
            .replace(
              SessionUser(
                id: 'existing-account-1',
                email: '',
                displayName: 'fresh session',
              ),
            );
        // A non-const instance is important: const fixture accounts are identical.
      } else if (change == 'settings') {
        (f.container.read(
          networkSettingsProvider.notifier,
        ) as GuestProbeSettings).replace(
          f.container.read(networkSettingsProvider).copyWith(syncEnabled: true),
        );
      } else if (change == 'maintenance') {
        final lease = f.db.beginMaintenance();
        f.db.endMaintenance(lease);
      } else {
        f.store.put(
          type: 'company',
          id: guestCompany,
          payload: {'id': guestCompany, 'local_only': true},
        );
      }
      await expectLater(bridge().confirmLink(checked), throwsStateError);
      expect(f.db.pendingSyncCount(), 0);
    });
  }

  test('new preview invalidates stale consent; a queued command cannot be replaced by a fresh revision', () async {
    final old = await review();
    await bridge().preview();
    await expectLater(bridge().confirmLink(old), throwsStateError);
    final frozen = bridge().reviewedLink!;
    final operation = await bridge().confirmLink(frozen);
    final original = f.db.syncOperation(operation)!['payload_json'];
    f.adapter.respond = (o) {
      final body = f.adapter.defaultBody(o);
      if (o.path == '/guest/link/preview') body['cartRevision'] = 'f' * 64;
      return f.adapter.jsonResponse(body);
    };
    await bridge().preview();
    await expectLater(
      bridge().confirmLink(bridge().reviewedLink!),
      throwsStateError,
    );
    expect(f.db.syncOperation(operation)!['payload_json'], original);
    expect(f.db.pendingSyncCount(), 1);
  });

  test('existing SyncEngine targets the domain adapter and acknowledges only matching scope', () async {
    final checked = await review();
    final operation = await bridge().confirmLink(checked);
    f.adapter.seen.clear();
    final engine = await f.container.read(syncEngineProvider.future);
    final result = await engine.runOnce(operationId: operation);
    expect(result.pushed, 1);
    expect(result.conflicts, 0);
    expect(f.adapter.seen.map((r) => '${r.method} ${r.path}'), [
      'GET /guest/link/capabilities',
      'POST /guest/link',
    ]);
    final request = f.adapter.seen.last;
    expect(request.headers['Idempotency-Key'], operation);
    expect(request.headers['x-guest-session'], guestPublicToken);
    expect(request.data, {
      'companyId': guestCompany,
      'warehouseId': guestWarehouse,
      'confirmed': true,
      'expectedOwnerUserId': 'existing-account-1',
      'expectedCartRevision': 'a' * 64,
      'expectedGuestRevision': 'b' * 64,
    });
    expect(f.db.syncOperation(operation)!['status'], 'applied');
    expect(bridge().linkProgress()?['server_linked'], true);
    expect(f.actor?.id, 'existing-account-1');
    expect(f.db.entityRecords('session_user'), isEmpty);
    expect(f.db.entityRecords('order'), isEmpty);
    expect(f.db.entityRecords('cart_line'), isEmpty);
  });

  for (final broken in [
    'owner',
    'operation',
    'company',
    'guest',
    'grant',
    'count',
    'revision',
  ]) {
    test(
      'bad $broken acknowledgement is held for review, never applied or rekeyed',
      () async {
        final checked = await review();
        final operation = await bridge().confirmLink(checked);
        f.adapter.seen.clear();
        f.adapter.respond = (o) {
          final body = f.adapter.defaultBody(o);
          if (broken == 'owner') body['owner_user_id'] = 'other-account';
          if (broken == 'operation') body['operation_id'] = 'other-operation';
          if (broken == 'company') body['company_id'] = 'other-company';
          if (broken == 'guest') body['guest_session_id'] = 'other-guest';
          if (broken == 'grant') body['grants_permissions'] = true;
          if (broken == 'count') body['linked_order_count'] = 1;
          if (broken == 'revision') body['cartRevision'] = 'invalid';
          return f.adapter.jsonResponse(body);
        };
        final result = await (await f.container.read(syncEngineProvider.future))
            .runOnce(operationId: operation);
        expect(result.conflicts, 1);
        expect(result.pushed, 0);
        expect(f.db.syncOperation(operation)!['status'], 'conflict');
        expect(bridge().linkProgress()?['server_linked'], false);
        expect(f.db.entityRecords(GuestLinkProtocol.entity), hasLength(1));
        expect(
          f.adapter.seen,
          hasLength(['owner', 'grant'].contains(broken) ? 1 : 2),
        );
      },
    );
  }

  test('unknown committed result replays the exact command and original proof without guest revalidation', () async {
    final checked = await review();
    final operation = await bridge().confirmLink(checked);
    f.adapter.seen.clear();
    final original = f.db.syncOperation(operation)!;
    f.adapter.respond = (o) => o.path == '/guest/link/capabilities'
        ? f.adapter.jsonResponse(f.adapter.defaultBody(o))
        : throw DioException(
            requestOptions: o,
            type: DioExceptionType.connectionError,
          );
    final engine = await f.container.read(syncEngineProvider.future);
    final first = await engine.runOnce(operationId: operation);
    expect(first.failed, 1);
    expect(f.db.syncOperation(operation)!['status'], 'failed');
    final saved = jsonDecode(
      f.storage.records[f.scope.storageScope]!,
    ) as Map<String, dynamic>;
    saved['expiresAt'] = '2000-01-01T00:00:00.000Z';
    f.storage.records[f.scope.storageScope] = jsonEncode(saved);
    f.db.retrySyncOperation(
      operation,
    ); // advance only the existing test queue's retry gate.
    f.adapter.respond = null;
    final retry = await engine.runOnce(operationId: operation);
    expect(retry.pushed, 1);
    expect(f.adapter.seen.map((r) => '${r.method} ${r.path}'), [
      'GET /guest/link/capabilities',
      'POST /guest/link',
      'GET /guest/link/capabilities',
      'POST /guest/link',
    ]);
    final posts = f.adapter.seen.where((r) => r.method == 'POST').toList();
    expect(
      posts.first.headers['Idempotency-Key'],
      posts.last.headers['Idempotency-Key'],
    );
    expect(posts.first.data, posts.last.data);
    expect(
      f.db.syncOperation(operation)!['request_hash'],
      original['request_hash'],
    );
    expect(
      f.db.syncOperation(operation)!['payload_json'],
      original['payload_json'],
    );
  });

  test(
    'private credential storage failures never leak into persisted sync errors',
    () async {
      final operation = await bridge().confirmLink(await review());
      f.adapter.seen.clear();
      f.storage.bindingReadFailure = Exception(
        'private-plugin-$guestPublicToken',
      );
      final result = await (await f.container.read(syncEngineProvider.future))
          .runOnce(operationId: operation);
      expect(result.conflicts, 1);
      expect(f.adapter.seen, isEmpty);
      for (final table in ['sync_operations', 'sync_conflicts']) {
        final data = jsonEncode(
          f.raw
              .select('SELECT * FROM $table')
              .map((r) => Map<String, Object?>.from(r))
              .toList(),
        );
        expect(data, isNot(contains(guestPublicToken)));
        expect(data, isNot(contains('private-plugin')));
      }
    },
  );

  test('tampered queued intent cannot bypass existing immutable operation evidence', () async {
    final operation = await bridge().confirmLink(await review());
    final original = f.db.syncOperation(operation)!;
    final payload =
        jsonDecode(original['payload_json'] as String) as Map<String, dynamic>;
    (payload['_guest_link_command'] as Map)['companyId'] = 'other-company';
    f.raw.execute(
      'UPDATE sync_operations SET payload_json=? WHERE operation_id=?',
      [jsonEncode(payload), operation],
    );
    f.adapter.seen.clear();
    final result = await (await f.container.read(syncEngineProvider.future))
        .runOnce(operationId: operation);
    expect(result.pushed, 0);
    expect(f.adapter.seen, isEmpty);
    expect(
      f.db.syncOperation(operation)!['request_hash'],
      original['request_hash'],
    );
    expect(
      f.db.pinnedSyncOperationVersion(f.db.syncOperation(operation)!),
      isNull,
    );
  });

  test('sync-disabled runtime and another selected scope cannot send or retarget a queued consent', () async {
    final operation = await bridge().confirmLink(await review());
    f.adapter.seen.clear();
    await f.container.read(syncEngineProvider.future);
    expect(
      await f.container.read(syncRuntimeProvider).runOperation(operation),
      isNull,
    );
    f.container
        .read(selectedWarehouseProvider.notifier)
        .select('another-warehouse');
    final result = await (await f.container.read(syncEngineProvider.future))
        .runOnce(operationId: operation);
    expect(result.pushed, 0);
    expect(f.adapter.seen, isEmpty);
    expect(f.db.syncOperation(operation)!['status'], 'pending');
    expect(bridge().linkProgress(), isNull);
  });
}

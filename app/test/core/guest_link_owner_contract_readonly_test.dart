import 'dart:convert';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/session/session_storage.dart';
import 'package:app/core/sync/sync_providers.dart';
import 'package:app/features/cart/guest_authority_bridge.dart';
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
  Future<String> queued() async {
    final bridge = f.container.read(guestAuthorityBridgeProvider);
    await bridge.prepare();
    f.account();
    await bridge.preview();
    return bridge.confirmLink(bridge.reviewedLink!);
  }

  for (final unsupported in [
    'missing_endpoint',
    'old_contract',
    'owner',
    'required',
    'replay',
    'grant',
    'phone',
    'null',
  ]) {
    test(
      'unsupported owner contract $unsupported prevents every irreversible POST',
      () async {
        final operation = await queued();
        final before = f.db.syncOperation(operation)!;
        f.adapter.seen.clear();
        f.adapter.respond = (o) {
          expect(o.path, '/guest/link/capabilities');
          expect(o.headers['x-guest-session'], isNull);
          if (unsupported == 'missing_endpoint') {
            return f.adapter.jsonResponse({'message': 'Not found'}, 404);
          }
          if (unsupported == 'null') return f.adapter.jsonResponse({});
          final body = f.adapter.defaultBody(o);
          if (unsupported == 'old_contract') body['owner_contract'] = 'old';
          if (unsupported == 'owner') body['owner_user_id'] = 'another-account';
          if (unsupported == 'required') {
            body['expectedOwnerUserIdRequired'] = false;
          }
          if (unsupported == 'replay') body['durable_receipt_replay'] = false;
          if (unsupported == 'grant') body['grants_permissions'] = true;
          if (unsupported == 'phone') body['phone_ownership_verified'] = true;
          return f.adapter.jsonResponse(body);
        };
        final result = await (await f.container.read(syncEngineProvider.future))
            .runOnce(operationId: operation);
        expect(result.conflicts, 1);
        expect(result.pushed, 0);
        expect(f.adapter.seen, hasLength(1));
        expect(f.adapter.seen.single.method, 'GET');
        expect(
          f.db.syncOperation(operation)!['payload_json'],
          before['payload_json'],
        );
        expect(
          f.db.syncOperation(operation)!['request_hash'],
          before['request_hash'],
        );
        expect(f.storage.records, hasLength(1));
      },
    );
  }

  test('cached actor is not trusted when its token belongs to another server account', () async {
    final operation = await queued();
    f.storage.tokens = const SessionTokens(
      authority: guestIssuer,
      accessToken: 'public-other-account',
      refreshToken: 'public-other-refresh',
    );
    f.adapter.seen.clear();
    f.adapter.respond = (o) {
      expect(o.path, '/guest/link/capabilities');
      expect(o.headers['Authorization'], 'Bearer public-other-account');
      final body = f.adapter.defaultBody(o);
      body['owner_user_id'] = 'other-account';
      return f.adapter.jsonResponse(body);
    };
    final result = await (await f.container.read(syncEngineProvider.future))
        .runOnce(operationId: operation);
    expect(result.conflicts, 1);
    expect(f.adapter.seen, hasLength(1));
    expect(f.actor?.id, 'existing-account-1');
  });

  test('token swap during capabilities blocks the write and retains the frozen operation', () async {
    final operation = await queued();
    final before = f.db.syncOperation(operation)!;
    f.adapter.seen.clear();
    f.adapter.respond = (o) {
      if (o.path == '/guest/link/capabilities') {
        final body = f.adapter.defaultBody(o);
        f.storage.tokens = const SessionTokens(
          authority: guestIssuer,
          accessToken: 'public-other-account',
          refreshToken: 'public-other-refresh',
        );
        return f.adapter.jsonResponse(body);
      }
      fail('No request beyond the capabilities check is allowed');
    };
    final result = await (await f.container.read(syncEngineProvider.future))
        .runOnce(operationId: operation);
    expect(result.pushed, 0);
    expect(result.failed, 0);
    expect(result.conflicts, 1);
    expect(f.adapter.seen.map((o) => (o.method, o.path)), [
      ('GET', '/guest/link/capabilities'),
    ]);
    expect(
      f.adapter.seen.single.headers['Authorization'],
      'Bearer public-account-vector',
    );
    expect(
      f.db.syncOperation(operation)!['request_hash'],
      before['request_hash'],
    );
    expect(
      f.db.syncOperation(operation)!['payload_json'],
      before['payload_json'],
    );
    expect(f.storage.tokens?.accessToken, 'public-other-account');
    expect(
      f.container
          .read(guestAuthorityBridgeProvider)
          .linkProgress()?['server_linked'],
      false,
    );
    expect(f.db.syncOperation(operation)!['operation_id'], operation);
    expect(f.storage.clears, 0);
    final persisted = jsonEncode(f.db.syncOperation(operation));
    expect(persisted, isNot(contains(guestPublicToken)));
    expect(persisted, isNot(contains('public-other-account')));
  });
}

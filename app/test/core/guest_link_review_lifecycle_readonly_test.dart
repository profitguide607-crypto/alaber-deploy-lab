import 'dart:async';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/sync/sync_providers.dart';
import 'package:app/features/cart/guest_authority_bridge.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'guest_authority_test_support.dart';

// Identity metadata only. No sales, cart items, orders or payment fixtures.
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
  Future<GuestLinkReview> ready() async {
    await bridge().prepare();
    f.account();
    await bridge().preview();
    return bridge().reviewedLink!;
  }

  for (final failure in [
    'storage',
    'offline',
    'revoked',
    'profile',
    'response',
    'network',
  ]) {
    test('failed re-review $failure invalidates earlier unsaved consent', () async {
      final old = await ready();
      final settings = f.container.read(networkSettingsProvider);
      final proofs = Map<String, String>.from(f.storage.records);
      f.adapter.seen.clear();
      if (failure == 'storage') {
        f.storage.bindingReadFailure = StateError('public-storage-probe');
      } else if (failure == 'offline') {
        (f.container.read(networkSettingsProvider.notifier)
                as GuestProbeSettings)
            .replace(settings.copyWith(mode: NetworkMode.offline));
      } else {
        f.adapter.respond = (o) {
          final body = f.adapter.defaultBody(o);
          if (failure == 'revoked' && o.path == '/guest/sessions') {
            return f.adapter.jsonResponse({'message': 'revoked'}, 403);
          }
          if (failure == 'profile' && o.path == '/auth/me') {
            body['user'] = {'id': 'other-account', 'status': 'active'};
          }
          if (failure == 'response' && o.path == '/guest/link/preview') {
            body['guest_session_id'] = 'other-guest';
          }
          if (failure == 'network' && o.path == '/guest/link/preview') {
            throw DioException(
              requestOptions: o,
              type: DioExceptionType.connectionError,
            );
          }
          return f.adapter.jsonResponse(body);
        };
      }
      await expectLater(bridge().preview(), throwsA(anything));
      expect(bridge().reviewedLink, isNull);
      // Restore the SAME settings and original proof: stale consent must still
      // fail, rather than relying only on a transient offline/context error.
      (f.container.read(networkSettingsProvider.notifier) as GuestProbeSettings)
          .replace(settings);
      f.storage.bindingReadFailure = null;
      f.adapter.respond = null;
      await expectLater(bridge().confirmLink(old), throwsStateError);
      expect(f.db.pendingSyncCount(), 0);
      expect(f.storage.records, proofs);
      expect(f.storage.clears, 0);
      expect(f.adapter.seen.where((o) => o.method == 'POST'), isEmpty);
      await bridge().preview();
      final fresh = bridge().reviewedLink!;
      expect(identical(fresh, old), false);
      final operation = await bridge().confirmLink(fresh);
      expect(f.db.syncOperation(operation)!['status'], 'pending');
    });
  }

  test('a rejected concurrent preview cannot let the earlier response republish consent', () async {
    final old = await ready();
    final entered = Completer<void>();
    final gate = Completer<void>();
    f.adapter.respond = (o) async {
      if (o.path == '/guest/link/preview') {
        entered.complete();
        await gate.future;
      }
      return f.adapter.jsonResponse(f.adapter.defaultBody(o));
    };
    final pending = bridge().preview();
    final rejected = expectLater(pending, throwsStateError);
    await entered.future;
    expect(bridge().reviewedLink, isNull);
    await expectLater(bridge().preview(), throwsStateError);
    gate.complete();
    await rejected;
    expect(bridge().reviewedLink, isNull);
    await expectLater(bridge().confirmLink(old), throwsStateError);
    expect(f.db.pendingSyncCount(), 0);
  });

  test(
    'superseding preview during secure read cannot queue stale consent',
    () async {
      final old = await ready();
      f.storage.readGate = Completer<void>();
      final pending = bridge().confirmLink(old);
      final rejected = expectLater(pending, throwsStateError);
      // confirmLink claims its existing shared busy gate synchronously.
      await expectLater(bridge().preview(), throwsStateError);
      f.storage.readGate!.complete();
      await rejected;
      expect(bridge().reviewedLink, isNull);
      expect(f.db.pendingSyncCount(), 0);
    },
  );

  test('failed re-review never deletes an already frozen operation or prevents its exact replay', () async {
    final old = await ready();
    final operation = await bridge().confirmLink(old);
    final original = Map<String, Object?>.from(f.db.syncOperation(operation)!);
    final proofs = Map<String, String>.from(f.storage.records);
    f.storage.bindingReadFailure = StateError('public-storage-probe');
    await expectLater(bridge().preview(), throwsStateError);
    await expectLater(bridge().confirmLink(old), throwsStateError);
    expect(f.db.syncOperation(operation), original);
    expect(f.storage.records, proofs);
    f.storage.bindingReadFailure = null;
    final engine = await f.container.read(syncEngineProvider.future);
    final result = await engine.runOnce(operationId: operation);
    expect(result.pushed, 1);
    final applied = f.db.syncOperation(operation)!;
    expect(applied['status'], 'applied');
    expect(applied['request_hash'], original['request_hash']);
    expect(applied['payload_json'], original['payload_json']);
    expect(f.db.entityRecords('cart_line'), isEmpty);
    expect(f.db.entityRecords('order'), isEmpty);
    expect(f.db.entityRecords('session_user'), isEmpty);
  });
}

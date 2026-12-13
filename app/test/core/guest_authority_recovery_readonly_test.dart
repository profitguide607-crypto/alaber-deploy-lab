import 'dart:async';

import 'package:app/core/session/session_providers.dart';
import 'package:app/core/session/session_storage.dart';
import 'package:app/features/cart/guest_authority_bridge.dart';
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

  test('late secure write retains original scoped recovery proof but cannot publish success for a new account', () async {
    final originalGuest = f.actor;
    f.storage.writeGate = Completer<void>();
    f.storage.writeEntered = Completer<void>();
    final pending = bridge().prepare();
    final failed = expectLater(pending, throwsStateError);
    // Synchronize on the storage boundary, not the earlier HTTP response.
    await f.storage.writeEntered!.future;
    f.account();
    f.storage.writeGate!.complete();
    await failed;
    expect(f.storage.writes, 1);
    expect(f.storage.records.keys.single, f.scope.storageScope);
    expect(f.actor?.id, 'existing-account-1');
    (f.container.read(sessionProvider.notifier) as GuestProbeSession).replace(
      originalGuest,
    );
    f.storage.writeEntered = null;
    f.adapter.seen.clear();
    await bridge().prepare();
    expect(f.adapter.seen.map((r) => r.method), ['GET']);
    expect(f.storage.writes, 1);
  });

  test(
    'guest endpoint 401 never refreshes or clears an unrelated account session',
    () async {
      final saved = f.storage.tokens;
      f.adapter.respond = (o) =>
          f.adapter.jsonResponse({'message': 'Not authorized'}, 401);
      await expectLater(
        bridge().prepare(),
        throwsA(
          isA<DioException>().having(
            (e) => e.response?.statusCode,
            'status',
            401,
          ),
        ),
      );
      expect(f.adapter.seen, hasLength(1));
      expect(f.adapter.seen.single.headers['Authorization'], isNull);
      expect(f.storage.tokens, same(saved));
      expect(f.storage.clears, 0);
      expect(f.storage.records, isEmpty);
    },
  );

  for (final authority in [null, 'https://another-issuer.invalid/v1']) {
    test(
      'guest proof cannot promote cached account with bearer authority $authority',
      () async {
        f.storage.tokens = SessionTokens(
          authority: authority,
          accessToken: 'other-public-account-vector',
          refreshToken: 'other-public-refresh-vector',
        );
        await bridge().prepare();
        f.account();
        f.adapter.seen.clear();
        await expectLater(bridge().preview(), throwsA(isA<DioException>()));
        expect(f.adapter.seen.map((r) => r.path), ['/guest/sessions']);
        expect(f.storage.records, hasLength(1));
        expect(f.storage.clears, 0);
      },
    );
  }

  test('account preview without the original scoped guest proof has no network side effects', () async {
    f.account();
    await expectLater(bridge().preview(), throwsStateError);
    expect(f.adapter.seen, isEmpty);
    expect(f.storage.records, isEmpty);
  });
}

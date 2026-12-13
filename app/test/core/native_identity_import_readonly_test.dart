import 'dart:async';
import 'dart:convert';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/networking/native_host_provider.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:flutter_test/flutter_test.dart';

import 'guest_authority_test_support.dart';
import 'native_identity_test_support.dart';
import 'workspace_scope_test_support.dart';

void main() {
  late NativeIdentityFixture x;
  setUp(() async {
    x = NativeIdentityFixture();
    await x.initialize();
  });
  tearDown(() => x.close());
  test('owner verification and separate consent transfer exact existing identity without local writes or grants', () async {
    final before = x.scope.f.db.entityRecords('session_user'),
        settings = x.container.read(networkSettingsProvider);
    final review = await x.service.preview(scopePassword);
    expect(x.process.requests, isEmpty);
    expect(review.userCount, 1);
    final result = await x.service.confirm(review);
    expect(result['identity_imported'], true);
    expect(result['authority_activated'], false);
    expect(x.process.requests, hasLength(1));
    final command = x.process.requests.single;
    final manifest = jsonDecode(command['manifestJson'] as String);
    expect(manifest['ownerId'], localScopeOwner);
    expect(manifest['users'][0]['id'], localScopeOwner);
    expect(manifest['users'][0]['credential'], scopeCredential);
    expect(jsonEncode(command).contains(scopePassword), false);
    expect(x.scope.f.db.entityRecords('session_user'), before);
    expect(
      identical(x.container.read(networkSettingsProvider), settings),
      true,
    );
    expect(x.scope.f.db.pendingSyncCount(), 0);
    expect(x.scope.f.db.requiresRestoreReview, false);
    expect(
      (await x.container.read(nativeHostProvider.future)).authorityReady,
      false,
    );
    expect(
      x.scope.f.adapter.seen,
      isEmpty,
      reason: 'never use the configured/cloud Dio client',
    );
  });
  for (final failure in [
    'password',
    'offline',
    'restore',
    'maintenance',
    'not-owner',
  ]) {
    test('$failure cannot transfer identity', () async {
      Object? lease;
      switch (failure) {
        case 'offline':
          (x.container.read(
            networkSettingsProvider.notifier,
          ) as GuestProbeSettings).replace(
            x.container
                .read(networkSettingsProvider)
                .copyWith(mode: NetworkMode.offline),
          );
        case 'restore':
          x.scope.f.db.setSyncMetadata('restore_review_required', 'yes');
        case 'maintenance':
          lease = x.scope.f.db.beginMaintenance();
        case 'not-owner':
          (x.container.read(sessionProvider.notifier) as GuestProbeSession)
              .replace(scopeAccount);
      }
      try {
        await expectLater(
          x.service.preview(failure == 'password' ? 'wrong' : scopePassword),
          throwsStateError,
        );
      } finally {
        if (lease != null) x.scope.f.db.endMaintenance(lease);
      }
      expect(x.process.requests, isEmpty);
    });
  }
  for (final change in [
    'account',
    'company',
    'warehouse',
    'settings',
    'source',
    'credential',
  ]) {
    test('changed $change invalidates unsent consent', () async {
      final review = await x.service.preview(scopePassword);
      switch (change) {
        case 'account':
          (x.container.read(sessionProvider.notifier) as GuestProbeSession)
              .replace(scopeAccount);
        case 'company':
          x.container
              .read(selectedCompanyProvider.notifier)
              .select('another-company');
        case 'warehouse':
          x.container
              .read(selectedWarehouseProvider.notifier)
              .select('another-warehouse');
        case 'settings':
          (x.container.read(
            networkSettingsProvider.notifier,
          ) as GuestProbeSettings).replace(
            x.container
                .read(networkSettingsProvider)
                .copyWith(deviceId: 'other-setting'),
          );
        case 'source':
          x.scope.store.put(
            type: 'session_user',
            id: localScopeOwner,
            payload: {
              'id': localScopeOwner,
              'email': localScopeEmail,
              'is_active': false,
            },
          );
        case 'credential':
          x.scope.storage.credential = null;
      }
      await expectLater(x.service.confirm(review), throwsStateError);
      expect(x.process.requests, isEmpty);
    });
  }
  for (final field in [
    'owner_user_id',
    'workspace_id',
    'request_hash',
    'imported_users',
    'authority_activated',
    'grants_permissions',
    'business_data_imported',
  ]) {
    test('malformed $field receipt cannot publish successful import', () async {
      final review = await x.service.preview(scopePassword);
      x.process.respond = (payload, current) async => {
        ...x.process.receipt(payload),
        field: field.endsWith('_id') || field == 'request_hash'
            ? 'wrong'
            : field == 'imported_users'
            ? 999
            : true,
      };
      await expectLater(x.service.confirm(review), throwsStateError);
      expect(x.scope.f.db.pendingSyncCount(), 0);
    });
  }
  test('unknown committed result reuses identical manifest hash and operation after re-verifying owner', () async {
    final first = await x.service.preview(scopePassword);
    x.process.respond = (p, current) async =>
        throw StateError('simulated_lost_receipt');
    await expectLater(x.service.confirm(first), throwsStateError);
    x.process.respond = null;
    final retry = await x.service.preview(scopePassword);
    expect(retry.requestHash, first.requestHash);
    expect(retry.operationId, first.operationId);
    await x.service.confirm(retry);
    expect(x.process.requests[0], x.process.requests[1]);
    expect(x.scope.f.db.pendingSyncCount(), 0);
  });
  test('changed credential during a transfer rejects late success without pretending server rollback', () async {
    final review = await x.service.preview(scopePassword),
        entered = Completer<void>(),
        release = Completer<void>();
    x.process.respond = (payload, current) async {
      entered.complete();
      await release.future;
      return x.process.receipt(payload);
    };
    final pending = x.service.confirm(review);
    final rejected = expectLater(pending, throwsStateError);
    await entered.future;
    x.scope.storage.credential = null;
    release.complete();
    await rejected;
    expect(x.process.requests, hasLength(1));
  });
  test('failed re-review cancels prior opaque consent', () async {
    final review = await x.service.preview(scopePassword);
    await expectLater(x.service.preview('wrong'), throwsStateError);
    await expectLater(x.service.confirm(review), throwsStateError);
    expect(x.process.requests, isEmpty);
  });
}

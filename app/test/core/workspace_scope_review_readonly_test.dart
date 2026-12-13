import 'dart:async';
import 'dart:convert';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'guest_authority_test_support.dart';
import 'workspace_scope_test_support.dart';

void main() {
  late WorkspaceScopeFixture x;
  setUp(() async {
    x = WorkspaceScopeFixture();
    await x.initialize();
  });
  tearDown(() => x.close());

  test('both existing owners and separate confirmation save only an explicit device-local mapping', () async {
    final beforeUsers = x.f.db.entityRecords('session_user');
    final principal = x.f.db.visitorPrincipalId();
    final review = await x.preview();
    expect(x.mappings, isEmpty);
    expect(review.localOwnerId, localScopeOwner);
    expect(review.localCompanyId, localScopeCompany);
    expect(review.remoteCompanyId, guestCompany);
    expect(review.localCompanyId, isNot(review.remoteCompanyId));
    await x.service.confirm(review);
    expect(x.mappings, hasLength(1));
    final mapping = jsonDecode(x.mappings.single['value'] as String);
    expect(mapping['local_owner_id'], localScopeOwner);
    expect(mapping['remote_account_id'], scopeAccount.id);
    for (final flag in [
      'authority_activated',
      'data_imported',
      'grants_permissions',
    ]) {
      expect(mapping[flag], false);
    }
    expect(x.f.db.entityRecords('session_user'), beforeUsers);
    expect(x.f.db.visitorPrincipalId(), principal);
    expect(x.store.get('company', localScopeCompany)!['local_only'], true);
    expect(x.f.db.pendingSyncCount(), 0);
    for (final type in [
      'order',
      'cart_line',
      'customer',
      'sales_invoice',
      'catalog_journal_entry',
    ]) {
      expect(x.f.db.entityRecords(type), isEmpty);
    }
    expect(x.f.adapter.seen, hasLength(2));
    for (final request in x.f.adapter.seen) {
      expect(request.method, 'GET');
      expect(request.path, '/auth/workspace-scope');
      expect(request.followRedirects, false);
      expect(request.extra['credentialAuthority'], guestIssuer);
      expect(request.queryParameters['expectedOwnerUserId'], scopeAccount.id);
      expect(request.headers.containsKey('x-guest-session'), false);
      expect(request.data, isNull);
      final text = jsonEncode([
        request.queryParameters,
        request.headers,
        mapping,
      ]);
      for (final secret in [
        scopePassword,
        scopeCredential,
        localScopeEmail,
        'existing-credential-scope',
      ]) {
        expect(text.contains(secret), false);
      }
    }
    expect(
      x.f.adapter.seen[0].queryParameters['challenge'],
      isNot(x.f.adapter.seen[1].queryParameters['challenge']),
    );
    await expectLater(x.service.confirm(review), throwsStateError);
    final second = await x.preview();
    await x.service.confirm(second);
    expect(
      x.mappings,
      hasLength(1),
      reason: 'same correspondence is replay-safe without another outbox',
    );
  });

  for (final failure in [
    'password',
    'not-owner',
    'guest',
    'offline',
    'restore',
    'maintenance',
  ]) {
    test('$failure cannot contact a server or save correspondence', () async {
      Object? lease;
      if (failure == 'not-owner') {
        x.store.put(
          type: 'session_user',
          id: localScopeOwner,
          payload: {
            'id': localScopeOwner,
            'email': localScopeEmail,
            'local_only': true,
          },
        );
      }
      if (failure == 'guest') {
        (x.f.container.read(sessionProvider.notifier) as GuestProbeSession)
            .replace(
              const SessionUser(
                id: 'guest:test',
                email: '',
                isGuest: true,
                isLocalOnly: true,
              ),
            );
      }
      if (failure == 'offline') {
        (x.f.container.read(
          networkSettingsProvider.notifier,
        ) as GuestProbeSettings).replace(
          x.f.container
              .read(networkSettingsProvider)
              .copyWith(mode: NetworkMode.offline),
        );
      }
      if (failure == 'restore') {
        x.f.db.setSyncMetadata('restore_review_required', 'yes');
      }
      if (failure == 'maintenance') lease = x.f.db.beginMaintenance();
      try {
        await expectLater(
          x.preview(password: failure == 'password' ? 'wrong' : scopePassword),
          throwsStateError,
        );
      } finally {
        if (lease != null) x.f.db.endMaintenance(lease);
      }
      expect(x.f.adapter.seen, isEmpty);
      expect(x.mappings, isEmpty);
    });
  }

  for (final invalid in [
    'owner',
    'company',
    'warehouse',
    'authority',
    'challenge',
    'grant',
    'import',
    'activate',
    'phone',
    'expiry',
  ]) {
    test(
      'invalid $invalid contract never publishes a review or correspondence',
      () async {
        x.f.adapter.respond = (r) {
          final body = x.body(r);
          switch (invalid) {
            case 'owner':
              body['owner_user_id'] = 'another-account';
            case 'company':
              (body['company'] as Map)['id'] = 'other-company';
            case 'warehouse':
              (body['warehouse'] as Map)['company_id'] = 'other-company';
            case 'authority':
              body['authority_id'] = 'not-a-hash';
            case 'challenge':
              body['challenge'] = '0' * 64;
            case 'grant':
              body['grants_permissions'] = true;
            case 'import':
              body['data_imported'] = true;
            case 'activate':
              body['authority_activated'] = true;
            case 'phone':
              body['phone_ownership_verified'] = true;
            case 'expiry':
              body['expires_at'] = '2000-01-01T00:00:00.000Z';
          }
          return x.f.adapter.jsonResponse(body);
        };
        await expectLater(x.preview(), throwsFormatException);
        expect(x.mappings, isEmpty);
      },
    );
  }

  for (final change in [
    'account',
    'authority',
    'company',
    'warehouse',
    'owner',
    'maintenance',
  ]) {
    test(
      'changed $change during delayed read cannot publish or persist consent',
      () async {
        final entered = Completer<void>(), release = Completer<void>();
        x.f.adapter.respond = (r) async {
          entered.complete();
          await release.future;
          return x.f.adapter.jsonResponse(x.body(r));
        };
        final pending = x.preview();
        final rejected = expectLater(
          pending,
          change == 'authority'
              ? throwsA(anyOf(isA<StateError>(), isA<DioException>()))
              : throwsStateError,
        );
        await entered.future;
        Object? lease;
        switch (change) {
          case 'account':
            (x.f.container.read(sessionProvider.notifier) as GuestProbeSession)
                .replace(const SessionUser(id: 'another-account', email: ''));
          case 'authority':
            (x.f.container.read(
              networkSettingsProvider.notifier,
            ) as GuestProbeSettings).replace(
              x.f.container
                  .read(networkSettingsProvider)
                  .copyWith(
                    cloudApiBaseUrl: 'https://another.invalid/v1',
                    apiBaseUrl: 'https://another.invalid/v1',
                  ),
            );
          case 'company':
            x.f.container
                .read(selectedCompanyProvider.notifier)
                .select('another-company');
          case 'warehouse':
            x.f.container
                .read(selectedWarehouseProvider.notifier)
                .select('another-warehouse');
          case 'owner':
            x.store.put(
              type: 'session_user',
              id: localScopeOwner,
              payload: {
                'id': localScopeOwner,
                'email': localScopeEmail,
                'is_active': false,
              },
            );
          case 'maintenance':
            lease = x.f.db.beginMaintenance();
        }
        release.complete();
        await rejected;
        if (lease != null) x.f.db.endMaintenance(lease);
        expect(x.mappings, isEmpty);
      },
    );
  }

  test('confirmation rereads permissions/revision before writing and does not overwrite an older mapping', () async {
    var review = await x.preview();
    x.f.adapter.respond = (r) =>
        x.f.adapter.jsonResponse({...x.body(r), 'revision': 'c' * 64});
    await expectLater(x.service.confirm(review), throwsStateError);
    expect(x.mappings, isEmpty);
    x.f.adapter.respond = (r) => x.f.adapter.jsonResponse(x.body(r));
    review = await x.preview();
    await x.service.confirm(review);
    final original = x.mappings;
    x.f.adapter.respond = (r) =>
        x.f.adapter.jsonResponse({...x.body(r), 'authority_id': 'd' * 64});
    review = await x.preview();
    await expectLater(x.service.confirm(review), throwsStateError);
    expect(x.mappings, original);
  });

  test('changed secure credential after review cannot authorize the second request', () async {
    final review = await x.preview();
    x.storage.credential = 'changed-existing-credential';
    await expectLater(x.service.confirm(review), throwsStateError);
    expect(x.f.adapter.seen, hasLength(1));
    expect(x.mappings, isEmpty);
  });

  test('credential revoked during confirmation network wait cannot save an earlier local approval', () async {
    final review = await x.preview();
    final entered = Completer<void>(), release = Completer<void>();
    x.f.adapter.respond = (r) async {
      entered.complete();
      await release.future;
      return x.f.adapter.jsonResponse(x.body(r));
    };
    final confirmation = x.service.confirm(review);
    final rejected = expectLater(confirmation, throwsStateError);
    await entered.future;
    x.storage.credential = null;
    release.complete();
    await rejected;
    expect(x.mappings, isEmpty);
  });

  test('failed re-review invalidates old unsaved consent', () async {
    final review = await x.preview();
    await expectLater(x.preview(password: 'wrong'), throwsStateError);
    await expectLater(x.service.confirm(review), throwsStateError);
    expect(x.f.adapter.seen, hasLength(1));
    expect(x.mappings, isEmpty);
  });
}

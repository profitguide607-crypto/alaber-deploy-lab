import 'dart:async';

import 'package:app/core/authorization/access_registry.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/features/account/native_permission_plan.dart';
import 'package:flutter_test/flutter_test.dart';

import 'native_permission_test_support.dart';
import 'workspace_scope_test_support.dart';

void main() {
  late NativePermissionFixture x;
  setUp(() async {
    x = NativePermissionFixture();
    await x.initialize();
  });
  tearDown(() => x.close());
  test('permission consent is separate, bound to definition and identity hashes, and never changes local authority or outbox', () async {
    final review = await x.preview(),
        n = x.definitions.native,
        db = x.definitions.native.scope.f.db;
    expect(n.process.requests, isEmpty);
    expect(review.permissions!.scopeCount, 1);
    expect(review.permissions!.permissionRows, registeredPermissions.length);
    expect(
      review.permissions!.command['definitionManifestHash'],
      review.definitions!.hash,
    );
    expect(
      review.permissions!.command['identityRequestHash'],
      review.requestHash,
    );
    final original = db.entityRecords('session_user');
    final result = await n.service.confirm(review);
    expect(result['grants_permissions'], true);
    expect(result['authority_activated'], false);
    expect(
      n.process.requests.single['protocol'],
      'native-permission-import-v1',
    );
    expect(n.process.requests.single.containsKey('plan'), false);
    expect(db.entityRecords('session_user'), original);
    expect(db.pendingSyncCount(), 0);
    expect(
      n.scope.store.get('company', localScopeCompany)!['local_only'],
      true,
    );
    await expectLater(n.service.confirm(review), throwsStateError);
  });
  for (final field in [
    'workspace_id',
    'owner_user_id',
    'protocol',
    'operation_id',
    'request_hash',
    'identity_request_hash',
    'definition_manifest_hash',
    'catalog_hash',
    'imported_scope_count',
    'imported_permission_rows',
    'permissions_imported',
    'grants_permissions',
    'authority_activated',
    'business_data_imported',
  ]) {
    test('malformed permission receipt $field is not confirmed', () async {
      final review = await x.preview(), n = x.definitions.native;
      n.process.respond = (c, current) async {
        final r = x.receipt(c);
        r[field] = r[field] is bool
            ? !(r[field] as bool)
            : r[field] is int
            ? 999
            : 'forged';
        return r;
      };
      await expectLater(n.service.confirm(review), throwsStateError);
      expect(n.scope.f.db.pendingSyncCount(), 0);
    });
  }
  test('lost permission receipt can be retried only after fresh owner proof using the identical operation key', () async {
    final first = await x.preview(), n = x.definitions.native;
    n.process.respond = (c, current) async => throw StateError('lost_ack');
    await expectLater(n.service.confirm(first), throwsStateError);
    n.process.respond = (c, current) async => x.receipt(c);
    final retry = await x.preview();
    expect(retry.permissions!.command, first.permissions!.command);
    await n.service.confirm(retry);
    expect(n.process.requests, hasLength(2));
  });
  test(
    'warehouse changes during permission request cannot publish success',
    () async {
      final entered = Completer<void>(),
          release = Completer<void>(),
          review = await x.preview(),
          n = x.definitions.native;
      n.process.respond = (c, current) async {
        entered.complete();
        await release.future;
        return x.receipt(c);
      };
      final rejected = expectLater(n.service.confirm(review), throwsStateError);
      await entered.future;
      n.container.read(selectedWarehouseProvider.notifier).select('another');
      release.complete();
      await rejected;
      expect(n.scope.f.db.pendingSyncCount(), 0);
    },
  );
  test(
    'changed source permission snapshot invalidates consent without sending',
    () async {
      final review = await x.preview(), n = x.definitions.native;
      n.scope.store.put(
        type: 'session_user',
        id: localScopeOwner,
        payload: {
          ...n.scope.store.get('session_user', localScopeOwner)!,
          'displayName': 'Source changed',
        },
      );
      await expectLater(n.service.confirm(review), throwsStateError);
      expect(n.process.requests, isEmpty);
    },
  );
  test('legacy nonboolean active flag requires explicit review instead of making a suspended user active', () async {
    final n = x.definitions.native;
    n.scope.store.put(
      type: 'session_user',
      id: localScopeOwner,
      payload: {
        ...n.scope.store.get('session_user', localScopeOwner)!,
        'is_active': 0,
      },
    );
    await expectLater(x.preview(), throwsStateError);
    expect(n.process.requests, isEmpty);
  });
  test('regular user with owner and admin role labels receives the original set only', () async {
    final ownerReview = await x.preview();
    final identity = {
      'users': [
        {
          'id': 'metadata-staff',
          'isWorkspaceOwner': false,
          'isActive': true,
          'mustChangePassword': false,
          'scopes': [
            {
              'companyId': localScopeCompany,
              'roles': ['admin', 'owner'],
              'permissions': ['catalog:read'],
            },
          ],
        },
      ],
    };
    final transfer = buildNativePermissions(identity, ownerReview.definitions!);
    expect(transfer.scopeCount, 1);
    expect(transfer.permissionRows, 1);
    final scopes = (identity['users'] as List).first['scopes'] as List;
    scopes.first['permissions'] = ['unknown:privilege'];
    expect(
      () => buildNativePermissions(identity, ownerReview.definitions!),
      throwsStateError,
    );
  });
  test(
    'permission mode requires the exact reviewed company definitions',
    () async {
      await expectLater(
        x.definitions.native.service.preview(
          scopePassword,
          permissionsOnly: true,
        ),
        throwsStateError,
      );
      expect(x.definitions.native.process.requests, isEmpty);
    },
  );
}

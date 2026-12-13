import 'package:app/core/routing/app_preferences.dart';
import 'package:app/features/account/native_identity_import_service.dart';

import 'workspace_scope_test_support.dart';

import 'package:flutter_test/flutter_test.dart';

import 'native_permission_reconcile_test_support.dart';

void main() {
  late NativePermissionReconcileFixture x;
  setUp(() async {
    x = NativePermissionReconcileFixture();
    await x.initialize();
  });
  tearDown(() => x.close());
  test('selection preview has no commit; separate approval restores only the frozen original target without local writes', () async {
    final parent = await x.parent(),
        n = x.original.definitions.native,
        before = x.original.definitions.native.scope.f.db.entityRecords(
          'session_user',
        );
    expect(x.requests, isEmpty);
    final review = await x.service.previewPermissionReconciliation(parent, {0});
    expect(x.requests, hasLength(1));
    expect(review.restoredScopes, 1);
    expect(review.missingIndices, {0});
    final result = await x.service.confirmPermissionReconciliation(review);
    expect(result['permissions_reconciled'], true);
    expect(result['authority_activated'], false);
    expect(x.requests, hasLength(2));
    expect(n.scope.f.db.entityRecords('session_user'), before);
    expect(n.scope.f.db.pendingSyncCount(), 0);
    expect(
      n.scope.store.get('company', localScopeCompany)!['local_only'],
      true,
    );
    await expectLater(
      x.service.confirmPermissionReconciliation(review),
      throwsStateError,
    );
  });
  for (final field in [
    'protocol',
    'workspace_id',
    'owner_user_id',
    'identity_request_hash',
    'definition_manifest_hash',
    'source_permission_hash',
    'challenge',
    'target_hash',
    'proof',
    'authority_activated',
    'business_data_imported',
    'expires_at',
    'scopes',
    'restored_scope_count',
  ]) {
    test('forged preview field $field cannot become approval', () async {
      final parent = await x.parent();
      x.original.definitions.native.process.respond = (c, current) async {
        final r = x.respond(c);
        r[field] = r[field] is bool ? !(r[field] as bool) : 'forged';
        return r;
      };
      await expectLater(
        x.service.previewPermissionReconciliation(parent, {0}),
        throwsStateError,
      );
      expect(x.requests, hasLength(1));
    });
  }
  for (final field in [
    'command_hash',
    'operation_id',
    'source_permission_hash',
    'target_hash',
    'restored_scope_count',
    'scopes',
    'permissions_reconciled',
    'grants_permissions',
    'authority_activated',
    'business_data_imported',
  ]) {
    test(
      'invalid committed receipt $field is not reported as success',
      () async {
        final parent = await x.parent(),
            review = await x.service.previewPermissionReconciliation(parent, {
              0,
            });
        x.original.definitions.native.process.respond = (c, current) async {
          final r = x.respond(c);
          r[field] = r[field] is bool ? !(r[field] as bool) : 'forged';
          return r;
        };
        await expectLater(
          x.service.confirmPermissionReconciliation(review),
          throwsStateError,
        );
        expect(x.original.definitions.native.scope.f.db.pendingSyncCount(), 0);
      },
    );
  }
  test('no targets means no request; invalid target indices never leave the client', () async {
    final p = await x.parent();
    await expectLater(
      x.service.previewPermissionReconciliation(p, {}),
      throwsStateError,
    );
    await expectLater(
      x.service.previewPermissionReconciliation(p, {999}),
      throwsStateError,
    );
    expect(x.requests, isEmpty);
  });
  test('cancellation or scope change discards prior consent and cannot send commit', () async {
    final p = await x.parent(),
        r = await x.service.previewPermissionReconciliation(p, {0});
    x.original.definitions.native.container
        .read(selectedWarehouseProvider.notifier)
        .select('changed');
    await expectLater(
      x.service.confirmPermissionReconciliation(r),
      throwsStateError,
    );
    expect(x.requests, hasLength(1));
  });
  test(
    'existing binding preview is a no-op and cannot be force-committed',
    () async {
      x.missing = false;
      final p = await x.parent(),
          r = await x.service.previewPermissionReconciliation(p, {0});
      expect(r.restoredScopes, 0);
      await expectLater(
        x.service.confirmPermissionReconciliation(r),
        throwsStateError,
      );
      expect(x.requests, hasLength(1));
    },
  );
  test(
    'new preview invalidates older approval and uses a fresh challenge',
    () async {
      final p = await x.parent(),
          first = await x.service.previewPermissionReconciliation(p, {0}),
          second = await x.service.previewPermissionReconciliation(p, {0});
      expect(x.requests[0]['challenge'], isNot(x.requests[1]['challenge']));
      await expectLater(
        x.service.confirmPermissionReconciliation(first),
        throwsStateError,
      );
      await x.service.confirmPermissionReconciliation(second);
    },
  );
}

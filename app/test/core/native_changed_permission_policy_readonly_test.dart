import 'package:app/features/account/native_identity_import_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'native_changed_permission_test_support.dart';

void main() {
  late NativeChangedPermissionFixture x;
  setUp(() async {
    x = NativeChangedPermissionFixture();
    await x.initialize();
  });
  tearDown(() => x.close());
  test('selected changed-source preview explicitly includes full definition proof and exact add/remove delta, then independent commit', () async {
    final parent = await x.base.parent(),
        index = parent.permissions!.scopes.indexWhere(
          (s) => s.userId == changedPolicyStaff,
        );
    final old = x.base.original.definitions.native.scope.f.db.entityRecords(
      'session_user',
    );
    final review = await x.base.service.previewPermissionReconciliation(
      parent,
      {index},
      changedSource: true,
    );
    expect(review.changedSource, true);
    expect(review.permissionDeltas.single['added'], ['catalog:write']);
    expect(review.permissionDeltas.single['removed'], ['catalog:read']);
    expect(x.base.requests.single['policy'], 'changed-source-permissions-v1');
    expect(
      x.base.requests.single['definitionManifest'],
      parent.definitions!.manifest,
    );
    final result = await x.base.service.confirmPermissionReconciliation(review);
    expect(result['changed_source_policy'], true);
    expect(result['authority_activated'], false);
    expect(
      x.base.original.definitions.native.scope.f.db.entityRecords(
        'session_user',
      ),
      old,
    );
    expect(x.base.original.definitions.native.scope.f.db.pendingSyncCount(), 0);
  });
  for (final invalid in [
    'before-unknown',
    'after-mismatch',
    'duplicate',
    'unsorted',
    'added',
    'removed',
    'mode',
    'count',
  ]) {
    test('$invalid permission delta cannot become consent', () async {
      final p = await x.base.parent(),
          index = p.permissions!.scopes.indexWhere(
            (s) => s.userId == changedPolicyStaff,
          );
      x.base.original.definitions.native.process.respond = (c, current) async {
        final r = x.respond(c), row = (r['scopes'] as List).first as Map;
        switch (invalid) {
          case 'before-unknown':
            row['permissions_before'] = ['unknown:permission'];
            break;
          case 'after-mismatch':
            row['permissions_after'] = ['catalog:read'];
            break;
          case 'duplicate':
            row['added'] = ['catalog:write', 'catalog:write'];
            break;
          case 'unsorted':
            row['permissions_before'] = ['orders:read', 'catalog:read'];
            break;
          case 'added':
            row['added'] = [];
            break;
          case 'removed':
            row['removed'] = [];
            break;
          case 'mode':
            r['changed_source_policy'] = false;
            break;
          case 'count':
            r['restored_scope_count'] = 0;
            break;
        }
        return r;
      };
      await expectLater(
        x.base.service.previewPermissionReconciliation(p, {
          index,
        }, changedSource: true),
        throwsStateError,
      );
      expect(x.base.requests, hasLength(1));
    });
  }
  test(
    'source changes after preview cancel policy commit without local fallback',
    () async {
      final p = await x.base.parent(),
          index = p.permissions!.scopes.indexWhere(
            (s) => s.userId == changedPolicyStaff,
          ),
          r = await x.base.service.previewPermissionReconciliation(p, {
            index,
          }, changedSource: true);
      seedChangedPolicyStaff(
        x.base.original.definitions.native.scope.store,
        permissions: [],
      );
      await expectLater(
        x.base.service.confirmPermissionReconciliation(r),
        throwsStateError,
      );
      expect(x.base.requests, hasLength(1));
    },
  );
  test('matching current and source policy is a no-op', () async {
    x.before = ['catalog:write'];
    final p = await x.base.parent(),
        index = p.permissions!.scopes.indexWhere(
          (s) => s.userId == changedPolicyStaff,
        ),
        r = await x.base.service.previewPermissionReconciliation(p, {
          index,
        }, changedSource: true);
    expect(r.restoredScopes, 0);
    await expectLater(
      x.base.service.confirmPermissionReconciliation(r),
      throwsStateError,
    );
  });
  test('committed changed-source policy must carry the correct policy receipt flag', () async {
    final p = await x.base.parent(),
        index = p.permissions!.scopes.indexWhere(
          (s) => s.userId == changedPolicyStaff,
        ),
        r = await x.base.service.previewPermissionReconciliation(p, {
          index,
        }, changedSource: true);
    x.base.original.definitions.native.process.respond = (c, current) async =>
        x.respond(c)..remove('changed_source_policy');
    await expectLater(
      x.base.service.confirmPermissionReconciliation(r),
      throwsStateError,
    );
  });
}

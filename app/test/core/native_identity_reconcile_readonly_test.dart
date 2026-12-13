import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/account/native_identity_import_service.dart';

import 'native_identity_reconcile_test_support.dart';
import 'workspace_scope_test_support.dart';

void main() {
  late NativeIdentityReconcileFixture x;
  setUp(() async {
    x = NativeIdentityReconcileFixture();
    await x.initialize();
  });
  tearDown(() => x.close());
  test('identity review and independent commit preserve local users, outbox and quarantine', () async {
    final parent = await x.parent(),
        before = x.native.scope.f.db.entityRecords('session_user');
    final p = await x.native.service.previewIdentityReconciliation(parent, {0});
    expect(p.changedUsers, 1);
    expect(p.deltas.single['credential_changed'], false);
    expect(x.requests, hasLength(1));
    expect(
      x.requests.single['protocol'],
      'native-identity-reconcile-preview-v1',
    );
    final r = await x.native.service.confirmIdentityReconciliation(p);
    expect(r['identities_reconciled'], true);
    expect(r['grants_permissions'], false);
    expect(r['authority_activated'], false);
    expect(x.native.scope.f.db.entityRecords('session_user'), before);
    expect(x.native.scope.f.db.pendingSyncCount(), 0);
    await expectLater(
      x.native.service.confirmIdentityReconciliation(p),
      throwsStateError,
    );
  });
  for (final invalid in [
    'target',
    'owner',
    'workspace',
    'challenge',
    'identity',
    'proof',
    'target-hash',
    'expired',
    'count',
    'delta-after',
    'delta-duplicate',
    'unknown-delta',
    'secret-field',
    'credential-flag',
    'negative-sessions',
    'grant',
    'activate',
    'phone-proof',
  ]) {
    test('$invalid cannot become identity consent', () async {
      final parent = await x.parent();
      x.native.process.respond = (c, current) async {
        final r = x.respond(c), row = (r['users'] as List).single as Map;
        switch (invalid) {
          case 'target':
            row['user_id'] = 'foreign-user';
            break;
          case 'owner':
            r['owner_user_id'] = 'foreign-owner';
            break;
          case 'workspace':
            r['workspace_id'] = 'b' * 64;
            break;
          case 'challenge':
            r['challenge'] = 'a' * 64;
            break;
          case 'identity':
            r['identity_request_hash'] = 'b' * 64;
            break;
          case 'proof':
            r['proof'] = 'invalid';
            break;
          case 'target-hash':
            r['target_hash'] = 'invalid';
            break;
          case 'expired':
            r['expires_at'] = DateTime.now().millisecondsSinceEpoch - 1;
            break;
          case 'count':
            r['changed_user_count'] = 0;
            break;
          case 'delta-after':
            (row['fields'] as List).single['after'] = 'wrong-source';
            break;
          case 'delta-duplicate':
            (row['fields'] as List).add((row['fields'] as List).single);
            break;
          case 'unknown-delta':
            (row['fields'] as List).single['field'] = 'password_hash';
            break;
          case 'secret-field':
            row['password_hash'] = 'private-verifier';
            break;
          case 'credential-flag':
            row['credential_changed'] = 'true';
            break;
          case 'negative-sessions':
            row['sessions_to_revoke'] = -1;
            break;
          case 'grant':
            r['grants_permissions'] = true;
            break;
          case 'activate':
            r['authority_activated'] = true;
            break;
          case 'phone-proof':
            r['phone_ownership_verified'] = true;
            break;
        }
        return r;
      };
      await expectLater(
        x.native.service.previewIdentityReconciliation(parent, {0}),
        throwsStateError,
      );
      expect(x.requests, hasLength(1));
    });
  }
  for (final field in [
    'users',
    'command_hash',
    'operation_id',
    'target_hash',
    'identity_request_hash',
    'changed_user_count',
    'grants_permissions',
    'phone_ownership_verified',
  ]) {
    test('malformed identity receipt $field cannot publish success', () async {
      final parent = await x.parent(),
          p = await x.native.service.previewIdentityReconciliation(parent, {0});
      x.native.process.respond = (c, current) async {
        final r = x.respond(c);
        r[field] = null;
        return r;
      };
      await expectLater(
        x.native.service.confirmIdentityReconciliation(p),
        throwsStateError,
      );
    });
  }
  for (final action in [
    'cancel',
    'source-change',
    'credential-change',
    'new-parent',
    'discard',
  ]) {
    test('$action invalidates identity approval without a commit', () async {
      final parent = await x.parent(),
          p = await x.native.service.previewIdentityReconciliation(parent, {0});
      switch (action) {
        case 'cancel':
          x.native.service.cancelReview();
          break;
        case 'source-change':
          final row = x.native.scope.store.get(
            'session_user',
            localScopeOwner,
          )!;
          x.native.scope.store.put(
            type: 'session_user',
            id: localScopeOwner,
            payload: {...row, 'display_name': 'Changed after preview'},
          );
          break;
        case 'credential-change':
          x.native.scope.storage.credential = scopeCredential.replaceFirst(
            'HCj0',
            'ACj0',
          );
          break;
        case 'new-parent':
          await x.parent();
          break;
        case 'discard':
          x.native.service.discardReconciliationPreview();
          break;
      }
      await expectLater(
        x.native.service.confirmIdentityReconciliation(p),
        throwsStateError,
      );
      expect(
        x.requests.where(
          (r) => r['protocol'] == 'native-identity-reconcile-commit-v1',
        ),
        isEmpty,
      );
    });
  }
  test('empty selection cannot send a preview', () async {
    final parent = await x.parent();
    await expectLater(
      x.native.service.previewIdentityReconciliation(parent, {}),
      throwsStateError,
    );
    expect(x.requests, isEmpty);
  });
  test('unchanged identity cannot be force committed', () async {
    x.changed = false;
    final parent = await x.parent(),
        p = await x.native.service.previewIdentityReconciliation(parent, {0});
    expect(p.changedUsers, 0);
    await expectLater(
      x.native.service.confirmIdentityReconciliation(p),
      throwsStateError,
    );
  });
}

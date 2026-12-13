import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/account/native_identity_import_service.dart';

import 'native_definition_reconcile_test_support.dart';
import 'workspace_scope_test_support.dart';

void main() {
  late NativeDefinitionReconcileFixture x;
  setUp(() async {
    x = NativeDefinitionReconcileFixture();
    await x.initialize();
  });
  tearDown(() => x.close());
  test('staged definition review verifies digest and source before separate commit without local/outbox writes', () async {
    final parent = await x.parent(),
        before = x.original.native.scope.f.db.entityRecords('company');
    final p = await x.original.native.service.previewDefinitionReconciliation(
      parent,
    );
    expect(p.changedRecords, 1);
    expect(p.deltas.single['action'], 'update');
    expect(x.requests.map((r) => r['protocol']), [
      'native-definition-reconcile-status-v1',
      'native-definition-reconcile-chunk-v1',
      'native-definition-reconcile-preview-v1',
      'native-definition-reconcile-review-v1',
    ]);
    final r = await x.original.native.service.confirmDefinitionReconciliation(
      p,
    );
    expect(r['definitions_reconciled'], true);
    expect(r['grants_permissions'], false);
    expect(r['authority_activated'], false);
    expect(x.original.native.scope.f.db.entityRecords('company'), before);
    expect(x.original.native.scope.f.db.pendingSyncCount(), 0);
    await expectLater(
      x.original.native.service.confirmDefinitionReconciliation(p),
      throwsStateError,
    );
  });
  for (final invalid in [
    'status-scope',
    'duplicate-indices',
    'chunk-hash',
    'preview-target',
    'preview-count',
    'preview-expired',
    'preview-grant',
    'review-target',
    'review-hash',
    'review-bytes',
    'after-mismatch',
    'unknown-field',
    'duplicate-field',
    'foreign-id',
    'delete-action',
    'currency-withdrawal',
  ]) {
    test('$invalid cannot become definition approval', () async {
      final parent = await x.parent();
      if ([
        'after-mismatch',
        'unknown-field',
        'duplicate-field',
        'foreign-id',
        'delete-action',
        'currency-withdrawal',
      ].contains(invalid)) {
        x.mutateDeltas = (deltas) {
          final row = deltas.single as Map, fields = row['fields'] as List;
          if (invalid == 'after-mismatch') {
            fields.single['after'] = 'not-the-source';
          }
          if (invalid == 'unknown-field') {
            fields.single['field'] = 'functionalCurrency';
          }
          if (invalid == 'duplicate-field') fields.add(fields.single);
          if (invalid == 'foreign-id') row['id'] = 'foreign-company';
          if (invalid == 'delete-action') row['action'] = 'delete';
          if (invalid == 'currency-withdrawal') {
            fields[0] = {
              'field': 'currencies',
              'before': ['EUR'],
              'after': [],
            };
          }
        };
      }
      x.original.native.process.respond = (c, current) async {
        final r = x.respond(c), phase = c['protocol'];
        if (invalid == 'status-scope' &&
            phase == 'native-definition-reconcile-status-v1') {
          r['workspace_id'] = 'a' * 64;
        }
        if (invalid == 'duplicate-indices' &&
            phase == 'native-definition-reconcile-status-v1') {
          r['received_indices'] = [0, 0];
        }
        if (invalid == 'chunk-hash' &&
            phase == 'native-definition-reconcile-chunk-v1') {
          r['chunk_hash'] = 'a' * 64;
        }
        if (phase == 'native-definition-reconcile-preview-v1') {
          if (invalid == 'preview-target') r['target_hash'] = 'invalid';
          if (invalid == 'preview-count') r['changed_record_count'] = 0;
          if (invalid == 'preview-expired') {
            r['expires_at'] = DateTime.now().millisecondsSinceEpoch - 1;
          }
          if (invalid == 'preview-grant') r['grants_permissions'] = true;
        }
        if (phase == 'native-definition-reconcile-review-v1') {
          if (invalid == 'review-target') r['target_hash'] = 'a' * 64;
          if (invalid == 'review-hash') r['chunk_hash'] = 'a' * 64;
          if (invalid == 'review-bytes') r['chunk_base64'] = 'W10=';
        }
        return r;
      };
      await expectLater(
        x.original.native.service.previewDefinitionReconciliation(parent),
        throwsStateError,
      );
      expect(
        x.requests.where(
          (r) => r['protocol'] == 'native-definition-reconcile-commit-v1',
        ),
        isEmpty,
      );
    });
  }
  for (final field in [
    'manifest_hash',
    'review_hash',
    'command_hash',
    'operation_id',
    'changed_record_count',
    'definitions_reconciled',
    'grants_permissions',
    'authority_activated',
  ]) {
    test(
      'malformed definition commit receipt $field is not accepted',
      () async {
        final parent = await x.parent(),
            p = await x.original.native.service.previewDefinitionReconciliation(
              parent,
            );
        x.original.native.process.respond = (c, current) async {
          final r = x.respond(c);
          r[field] = null;
          return r;
        };
        await expectLater(
          x.original.native.service.confirmDefinitionReconciliation(p),
          throwsStateError,
        );
      },
    );
  }
  for (final scenario in [
    'cancel',
    'source-change',
    'credential-change',
    'new-parent',
    'discard',
  ]) {
    test('$scenario invalidates definition approval', () async {
      final parent = await x.parent(),
          p = await x.original.native.service.previewDefinitionReconciliation(
            parent,
          );
      switch (scenario) {
        case 'cancel':
          x.original.native.service.cancelReview();
          break;
        case 'source-change':
          final row = x.original.native.scope.store.get(
            'company',
            localScopeCompany,
          )!;
          x.original.native.scope.store.put(
            type: 'company',
            id: localScopeCompany,
            payload: {...row, 'name_en': 'Changed during review'},
          );
          break;
        case 'credential-change':
          x.original.native.scope.storage.credential = scopeCredential
              .replaceFirst('HCj0', 'ACj0');
          break;
        case 'new-parent':
          await x.parent();
          break;
        case 'discard':
          x.original.native.service.discardReconciliationPreview();
          break;
      }
      await expectLater(
        x.original.native.service.confirmDefinitionReconciliation(p),
        throwsStateError,
      );
      expect(
        x.requests.where(
          (r) => r['protocol'] == 'native-definition-reconcile-commit-v1',
        ),
        isEmpty,
      );
    });
  }
  test('no-change definition cannot be force committed', () async {
    x.changed = false;
    final parent = await x.parent(),
        p = await x.original.native.service.previewDefinitionReconciliation(
          parent,
        );
    expect(p.changedRecords, 0);
    await expectLater(
      x.original.native.service.confirmDefinitionReconciliation(p),
      throwsStateError,
    );
  });
  test(
    'lost stage ack resumes identical chunk only after a fresh owner review',
    () async {
      final parent = await x.parent();
      var lost = false;
      x.original.native.process.respond = (c, current) async {
        final r = x.respond(c);
        if (c['protocol'] == 'native-definition-reconcile-chunk-v1' && !lost) {
          lost = true;
          throw StateError('lost-stage-ack');
        }
        return r;
      };
      await expectLater(
        x.original.native.service.previewDefinitionReconciliation(parent),
        throwsStateError,
      );
      final fresh = await x.parent(),
          p = await x.original.native.service.previewDefinitionReconciliation(
            fresh,
          );
      expect(p.changedRecords, 1);
      expect(
        x.requests.where(
          (r) => r['protocol'] == 'native-definition-reconcile-chunk-v1',
        ),
        hasLength(1),
      );
    },
  );
}

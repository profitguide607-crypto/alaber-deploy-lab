@Tags(['integration-live'])
library;

import 'dart:convert';

import 'package:app/core/routing/app_preferences.dart';
import 'package:app/features/account/native_identity_import_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'native_account_key_live_support.dart';
import 'native_company_policy_test_support.dart';
import 'workspace_scope_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late NativeAccountKeyLiveFixture h;
  setUp(() async {
    h = policyLiveFixture();
    await h.initialize();
  });
  tearDown(() => h.close());
  test('real full AppModule policy transfer performs two checks, bounded complete review, no-write preflight and one owner confirmation', () async {
    final before = await h.inspect(),
        source = policyFingerprint(h),
        count = h.x.native.process.requests.length;
    final review = await h.x.native.service.previewCompanyPolicy(
      await h.parent(),
    );
    expect(review.mappingsConfigured, true);
    expect(review.targetRevision, 0);
    expect(await h.inspect(), before);
    final protocols = h.x.native.process.requests
        .skip(count)
        .map((r) => r['protocol'])
        .toList();
    expect(protocols.take(2), [
      'native-company-policy-review1-v1',
      'native-company-policy-review2-v1',
    ]);
    expect(protocols, contains('native-company-policy-review-page-v1'));
    expect(protocols.last, 'native-company-policy-prepare-v1');
    expect(
      h.x.native.process.requests
          .skip(count)
          .every((r) => !r.containsKey('approved')),
      true,
    );
    final receipt = await h.x.native.service.confirmCompanyPolicy(review),
        after = await h.inspect();
    expect(receipt['owner_confirmations_required'], 1);
    expect(receipt['authority_activated'], false);
    expect(receipt['source_revision'], 7);
    expect(receipt['target_revision'], 1);
    expect(after['policy_receipts'], 1);
    expect(after['policy_audits'], 1);
    final saved = (after['policies'] as List).single;
    expect(saved['revision'], 1);
    expect(saved['native_source_revision'], 7);
    expect(saved['cost_mapping_revision'], 3);
    expect(saved['cost_mappings_approved_by'], localScopeOwner);
    for (final field in policyAccountFields) {
      expect(saved[field], policyRow(h)[field]);
    }
    expect(policyFingerprint(h), source);
    expect(h.x.native.scope.f.db.pendingSyncCount(), 0);
    expect(after['schema'], h.bootSchema);
    expect(after['has_083'], true);
    expect(after['foreign_keys'], isEmpty);
    expect((after['business'] as Map).values.every((n) => n == 0), true);
    final attempts = h.x.native.process.requests.length;
    await expectLater(
      h.x.native.service.confirmCompanyPolicy(review),
      throwsStateError,
    );
    expect(h.x.native.process.requests.length, attempts);
    expect(
      await h.rawStatus('companies/$localScopeCompany/accounting-policy'),
      423,
    );
  });
  for (final kind in [
    'cancel',
    'company',
    'warehouse',
    'credential',
    'source-revision',
    'source-mappings',
  ]) {
    test(
      'pending policy consent is invalid after changed $kind with no commit send',
      () async {
        final review = await h.x.native.service.previewCompanyPolicy(
          await h.parent(),
        );
        final count = h.x.native.process.requests.length;
        if (kind == 'cancel') h.x.native.service.cancelReview();
        if (kind == 'company') {
          h.x.native.container
              .read(selectedCompanyProvider.notifier)
              .select('foreign-company');
        }
        if (kind == 'warehouse') {
          h.x.native.container
              .read(selectedWarehouseProvider.notifier)
              .select('foreign-warehouse');
        }
        if (kind == 'credential') h.x.native.scope.storage.credential = null;
        if (kind == 'source-revision') editPolicy(h, {'revision': 8});
        if (kind == 'source-mappings') {
          editPolicy(h, {'rounding_account_id': null});
        }
        await expectLater(
          h.x.native.service.confirmCompanyPolicy(review),
          throwsStateError,
        );
        expect(h.x.native.process.requests.length, count);
        expect((await h.inspect())['policy_receipts'], 0);
      },
    );
  }
  for (final kind in [
    'workspace',
    'source',
    'target',
    'revision',
    'page',
    'delta',
    'preflight',
  ]) {
    test(
      'client refuses incorrect $kind in authenticated policy review before human approval',
      () async {
        h.transform = (value) async {
          if (kind == 'workspace') value['workspace_id'] = '0' * 64;
          if (value['protocol'] == 'native-company-policy-review2-v1') {
            if (kind == 'source') value['source_hash'] = '0' * 64;
            if (kind == 'target') value['target_hash'] = 'invalid';
            if (kind == 'revision') value['source_revision'] = 999;
          }
          if (value['protocol'] == 'native-company-policy-review-page-v1') {
            if (kind == 'page') value['chunk_hash'] = '0' * 64;
            if (kind == 'delta') {
              final rows = jsonDecode(
                utf8.decode(base64Decode(value['chunk_base64'] as String)),
              ) as List;
              rows.first['company_id'] = 'foreign';
              final bytes = utf8.encode(jsonEncode(rows));
              value['chunk_base64'] = base64Encode(
                bytes,
              ); // Even a modified page with an old digest is refused.
            }
          }
          if (kind == 'preflight' &&
              value['protocol'] == 'native-company-policy-prepare-v1') {
            value['human_approval_recorded'] = true;
          }
          return value;
        };
        await expectLater(
          h.x.native.service.previewCompanyPolicy(await h.parent()),
          throwsStateError,
        );
        expect(
          h.x.native.process.requests.where(
            (r) => r['protocol'] == 'native-company-policy-commit-v1',
          ),
          isEmpty,
        );
        expect((await h.inspect())['policy_receipts'], 0);
      },
    );
  }
  test('real audit failure rolls canonical fiscal policy, immutable seal and receipt back, preserving local policy', () async {
    final review = await h.x.native.service.previewCompanyPolicy(
          await h.parent(),
        ),
        before = await h.inspect(),
        source = policyFingerprint(h);
    await h.metadata({'action': 'fail-policy-audit'});
    await expectLater(
      h.x.native.service.confirmCompanyPolicy(review),
      throwsStateError,
    );
    expect(await h.inspect(), before);
    expect(policyFingerprint(h), source);
  });
  test('committed receipt tampering is reported unconfirmed; no false rollback or automatic owner replay', () async {
    final review = await h.x.native.service.previewCompanyPolicy(
      await h.parent(),
    );
    h.transform = (value) async {
      if (value['protocol'] == 'native-company-policy-commit-v1') {
        value['target_revision'] = 999;
      }
      return value;
    };
    await expectLater(
      h.x.native.service.confirmCompanyPolicy(review),
      throwsStateError,
    );
    expect((await h.inspect())['policy_receipts'], 1);
    final count = h.x.native.process.requests.length;
    await expectLater(
      h.x.native.service.confirmCompanyPolicy(review),
      throwsStateError,
    );
    expect(h.x.native.process.requests.length, count);
  });
  test('higher original source revision is preserved across a later explicit reconciliation, not overwritten by server revision', () async {
    await h.x.native.service.confirmCompanyPolicy(
      await h.x.native.service.previewCompanyPolicy(await h.parent()),
    );
    editPolicy(h, {
      'revision': 8,
      'fiscal_starts_on': '2027-01-01',
      'fiscal_ends_on': '2027-12-31',
    });
    final receipt = await h.x.native.service.confirmCompanyPolicy(
      await h.x.native.service.previewCompanyPolicy(await h.parent()),
    );
    expect(receipt['source_revision'], 8);
    expect(receipt['target_revision'], 2);
    expect((await h.inspect())['policy_receipts'], 2);
  });
  test(
    'unknown source policy fields are not silently dropped before transport',
    () async {
      editPolicy(h, {'unimplemented_policy': true});
      final count = h.x.native.process.requests.length;
      await expectLater(
        h.x.native.service.previewCompanyPolicy(await h.parent()),
        throwsStateError,
      );
      expect(h.x.native.process.requests.length, count);
    },
  );
  test('real UTF-8 review reconstructs every bounded page before policy owner consent', () async {
    editPolicy(h, {'cost_mappings_reason': 'م' * 1000});
    await h.x.native.service.confirmCompanyPolicy(
      await h.x.native.service.previewCompanyPolicy(await h.parent()),
    );
    editPolicy(h, {
      'revision': 8,
      'cost_mapping_revision': 4,
      'cost_mappings_reason': 'ن' * 1000,
    });
    final count = h.x.native.process.requests.length;
    final review = await h.x.native.service.previewCompanyPolicy(
      await h.parent(),
    );
    final pages = h.x.native.process.requests
        .skip(count)
        .where((r) => r['protocol'] == 'native-company-policy-review-page-v1')
        .toList();
    expect(pages.length, greaterThan(1));
    expect((await h.inspect())['policy_receipts'], 1);
    final receipt = await h.x.native.service.confirmCompanyPolicy(review);
    expect(receipt['target_revision'], 2);
    expect((await h.inspect())['policy_receipts'], 2);
  });
  test('source changing while awaiting a technical check invalidates the whole review before any consent', () async {
    final respond = h.x.native.process.respond!;
    h.x.native.process.respond = (payload, current) async {
      final response = await respond(payload, current);
      if (payload['protocol'] == 'native-company-policy-review1-v1') {
        editPolicy(h, {'revision': 8});
      }
      return response;
    };
    await expectLater(
      h.x.native.service.previewCompanyPolicy(await h.parent()),
      throwsStateError,
    );
    expect((await h.inspect())['policy_receipts'], 0);
    expect(
      h.x.native.process.requests.where(
        (r) => r['protocol'] == 'native-company-policy-commit-v1',
      ),
      isEmpty,
    );
  });
}

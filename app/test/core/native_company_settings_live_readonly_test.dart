@Tags(['integration-live'])
library;

import 'package:app/core/routing/app_preferences.dart';
import 'package:app/features/account/native_company_settings_snapshot.dart';
import 'package:app/features/account/native_identity_import_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'native_account_key_live_support.dart';
import 'native_company_settings_test_support.dart';
import 'workspace_scope_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late NativeAccountKeyLiveFixture h;
  setUp(() async {
    h = companySettingsFixture();
    await h.initialize();
  });
  tearDown(() => h.close());
  for (final kind in ['profile', 'tax']) {
    test(
      'real $kind source stages and reviews without canonical writes then commits once with original dates/evidence over full AppModule',
      () async {
        final snapshot = nativeCompanySettingsSnapshot(
              h.x.native.scope.store,
              localScopeCompany,
              kind,
            ),
            before = await h.inspect();
        final review = await h.x.native.service.previewCompanySettings(
          await h.parent(),
          kind,
        );
        expect(await h.inspect(), before);
        expect(review.deltas, isNotEmpty);
        expect(
          h.x.native.process.requests.where(
            (r) => r['protocol'] == 'native-company-settings-commit-v1',
          ),
          isEmpty,
        );
        final receipt = await h.x.native.service.confirmCompanySettings(review),
            after = await h.inspect();
        expect(receipt['settings_reconciled'], true);
        expect(receipt['owner_confirmations_required'], 1);
        expect(receipt['authority_activated'], false);
        expect(after['settings_receipts'], 1);
        expect(after['settings_audits'], 1);
        expect(after['schema'], h.bootSchema);
        expect(after['has_083'], true);
        expect(
          nativeCompanySettingsSnapshot(
            h.x.native.scope.store,
            localScopeCompany,
            kind,
          ).context,
          snapshot.context,
        );
        expect(h.x.native.scope.f.db.pendingSyncCount(), 0);
        expect((after['business'] as Map).values.every((n) => n == 0), true);
        if (kind == 'profile') {
          final profile = (after['profiles'] as List).firstWhere(
            (p) => p['id'] == localScopeCompany,
          );
          expect(profile['address_line'], 'Original source address');
          expect(profile['country_code'], 'YE');
        } else {
          expect(
            (after['tax_rules'] as List).single['approval_status'],
            'approved',
          );
          expect(
            (after['tax_versions'] as List).singleWhere(
              (v) => v['company_id'] == localScopeCompany,
            )['effective_from'],
            '2024-01-01',
          );
          expect(
            (after['tax_settings'] as List).singleWhere(
              (v) => v['company_id'] == localScopeCompany,
            )['revision'],
            2,
          );
        }
        final count = h.x.native.process.requests.length;
        await expectLater(
          h.x.native.service.confirmCompanySettings(review),
          throwsStateError,
        );
        expect(h.x.native.process.requests.length, count);
      },
    );
  }
  for (final kind in ['profile', 'tax']) {
    for (final change in ['source', 'company', 'credential', 'cancel']) {
      test(
        '$kind pending consent rejects changed $change before transport',
        () async {
          final review = await h.x.native.service.previewCompanySettings(
                await h.parent(),
                kind,
              ),
              count = h.x.native.process.requests.length;
          if (change == 'company') {
            h.x.native.container
                .read(selectedCompanyProvider.notifier)
                .select('foreign');
          }
          if (change == 'credential') {
            h.x.native.scope.storage.credential = null;
          }
          if (change == 'cancel') {
            h.x.native.service.cancelReview();
          }
          if (change == 'source') {
            final type = kind == 'profile'
                    ? 'company'
                    : 'local_sales_tax_settings',
                store = h.x.native.scope.store,
                row = store.get(type, localScopeCompany)!;
            store.put(
              type: type,
              id: localScopeCompany,
              payload: {
                ...row,
                if (kind == 'profile')
                  'city': 'Changed source city'
                else
                  'revision': 3,
              },
            );
          }
          await expectLater(
            h.x.native.service.confirmCompanySettings(review),
            throwsStateError,
          );
          expect(h.x.native.process.requests.length, count);
          expect((await h.inspect())['settings_receipts'], 0);
        },
      );
    }
  }
  test('tax snapshot binds storage audit IDs without rewriting payloads or including unrelated company events', () async {
    final store = h.x.native.scope.store;
    final before = store.list('audit_event').toString();
    final original = nativeCompanySettingsSnapshot(
      store,
      localScopeCompany,
      'tax',
    );
    expect((original.source['audits'] as List).length, 3);
    expect(store.list('audit_event').every((r) => !r.containsKey('id')), true);
    store.put(
      type: 'audit_event',
      id: 'unrelated-original-event',
      payload: {
        '_company': localScopeCompany,
        'action': 'profile.viewed',
        'resource_id': localScopeCompany,
      },
    );
    expect(
      nativeCompanySettingsSnapshot(store, localScopeCompany, 'tax').json,
      original.json,
    );
    expect(
      store
          .list('audit_event')
          .where((r) => r['action'] != 'profile.viewed')
          .toList()
          .toString(),
      before,
    );
    await h.x.native.service.confirmCompanySettings(
      await h.x.native.service.previewCompanySettings(await h.parent(), 'tax'),
    );
    expect((await h.inspect())['settings_receipts'], 1);
  });
  test(
    'tax snapshot rejects mismatching payload and storage IDs before transport',
    () async {
      final store = h.x.native.scope.store;
      final row = store.list('local_sales_tax_rule').single;
      store.put(
        type: 'local_sales_tax_rule',
        id: row['id'] as String,
        payload: {...row, 'id': 'foreign-storage-id'},
      );
      final count = h.x.native.process.requests.length;
      expect(
        () => nativeCompanySettingsSnapshot(store, localScopeCompany, 'tax'),
        throwsStateError,
      );
      expect(h.x.native.process.requests.length, count);
    },
  );
  test('differing private logo is preserved as a deferred reference and never becomes a server/public URL', () async {
    final store = h.x.native.scope.store,
        row = store.get('company', localScopeCompany)!;
    store.put(
      type: 'company',
      id: localScopeCompany,
      payload: {...row, 'logo_url': 'file:///private/original-logo.png'},
    );
    final review = await h.x.native.service.previewCompanySettings(
      await h.parent(),
      'profile',
    );
    expect(review.mediaDeferred, true);
    final receipt = await h.x.native.service.confirmCompanySettings(review);
    expect(receipt['logo_reference_deferred'], true);
    final saved = ((await h.inspect())['profiles'] as List).firstWhere(
      (p) => p['id'] == localScopeCompany,
    );
    expect(saved['logo_url'], null);
  });
  test('audit failure rolls historical tax rows, settings head and all receipts back', () async {
    final review = await h.x.native.service.previewCompanySettings(
          await h.parent(),
          'tax',
        ),
        before = await h.inspect();
    await h.metadata({'action': 'fail-settings-audit'});
    await expectLater(
      h.x.native.service.confirmCompanySettings(review),
      throwsStateError,
    );
    expect(await h.inspect(), before);
  });
  test('two profile revisions remain accepted in the definition overlay without changing source data', () async {
    await h.x.native.service.confirmCompanySettings(
      await h.x.native.service.previewCompanySettings(
        await h.parent(),
        'profile',
      ),
    );
    final store = h.x.native.scope.store,
        row = store.get('company', localScopeCompany)!;
    store.put(
      type: 'company',
      id: localScopeCompany,
      payload: {
        ...row,
        'name_en': 'Second explicit company name',
        'city': 'Second original city',
      },
    );
    await h.x.native.service.confirmCompanySettings(
      await h.x.native.service.previewCompanySettings(
        await h.parent(),
        'profile',
      ),
    );
    expect((await h.inspect())['settings_receipts'], 2);
  });
  for (final field in ['workspace', 'target', 'page', 'preflight']) {
    test(
      'settings refuses altered authenticated $field review before owner consent',
      () async {
        h.transform = (value) async {
          if (field == 'workspace') value['workspace_id'] = '0' * 64;
          if (field == 'target' &&
              value['protocol'] == 'native-company-settings-review2-v1') {
            value['target_hash'] = 'invalid';
          }
          if (field == 'page' &&
              value['protocol'] == 'native-company-settings-review-page-v1') {
            value['chunk_hash'] = '0' * 64;
          }
          if (field == 'preflight' &&
              value['protocol'] == 'native-company-settings-prepare-v1') {
            value['human_approval_recorded'] = true;
          }
          return value;
        };
        await expectLater(
          h.x.native.service.previewCompanySettings(await h.parent(), 'tax'),
          throwsStateError,
        );
        expect(
          h.x.native.process.requests.where(
            (r) => r['protocol'] == 'native-company-settings-commit-v1',
          ),
          isEmpty,
        );
        expect((await h.inspect())['settings_receipts'], 0);
      },
    );
  }
  for (final field in [
    'source_hash',
    'command_hash',
    'target_hash',
    'owner_confirmations_required',
    'settings_reconciled',
    'authority_activated',
  ]) {
    test(
      'altered $field receipt stays unconfirmed without automatic replay or false rollback',
      () async {
        final review = await h.x.native.service.previewCompanySettings(
          await h.parent(),
          'tax',
        );
        h.transform = (value) async {
          if (value['protocol'] == 'native-company-settings-commit-v1') {
            value[field] = field == 'owner_confirmations_required'
                ? 2
                : field == 'settings_reconciled'
                ? false
                : field == 'authority_activated'
                ? true
                : '0' * 64;
          }
          return value;
        };
        await expectLater(
          h.x.native.service.confirmCompanySettings(review),
          throwsStateError,
        );
        expect((await h.inspect())['settings_receipts'], 1);
        final count = h.x.native.process.requests.length;
        await expectLater(
          h.x.native.service.confirmCompanySettings(review),
          throwsStateError,
        );
        expect(h.x.native.process.requests.length, count);
      },
    );
  }
}

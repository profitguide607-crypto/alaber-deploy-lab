@Tags(['integration-live'])
library;

import 'dart:convert';

import 'package:app/core/routing/app_preferences.dart';
import 'package:app/features/account/native_account_key_plan.dart';
import 'package:app/features/account/native_identity_import_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'native_account_key_live_support.dart';
import 'native_definition_test_support.dart';
import 'workspace_scope_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late NativeAccountKeyLiveFixture h;
  setUp(() async {
    h = NativeAccountKeyLiveFixture();
    await h.initialize();
  });
  tearDown(() => h.close());

  test('actual Dart owner flow uses sealed HTTP on the unified schema, two read-only checks and one final consent; audited receipt and quarantine persist', () async {
    final db = h.x.native.scope.f.db, before = await h.inspect();
    final source = db.entityRecords('ledger_account'),
        count = h.x.native.process.requests.length;
    final parent = await h.parent();
    final review = await h.x.native.service.previewAccountKeys(
      parent,
      h.selection,
    );
    expect(review.changedCount, 2);
    expect(h.x.native.process.requests.skip(count).map((r) => r['protocol']), [
      'native-account-keys-review1-v1',
      'native-account-keys-review2-v1',
      'native-account-keys-prepare-v1',
    ]);
    expect(
      h.x.native.process.requests
          .skip(count)
          .every((r) => !r.containsKey('approved')),
      true,
    );
    expect(await h.inspect(), before);
    final receipt = await h.x.native.service.confirmAccountKeys(review);
    expect(receipt['keys_bound'], true);
    expect(receipt['owner_approvals_required'], 1);
    final after = await h.inspect();
    expect(after['schema'], h.bootSchema);
    expect(after['has_083'], true);
    expect(after['receipts'], 1);
    expect(after['audits'], 1);
    expect((after['business'] as Map).values.every((n) => n == 0), true);
    expect(after['foreign_keys'], isEmpty);
    expect((after['keys'] as List).map((r) => r['system_key']).toSet(), {
      'assets',
      'inventory_transit',
    });
    expect(db.entityRecords('ledger_account'), source);
    expect(db.pendingSyncCount(), 0);
    expect(h.x.native.scope.f.adapter.seen, isEmpty);
    await expectLater(
      h.x.native.service.confirmAccountKeys(review),
      throwsStateError,
    );
    await expectLater(h.send(h.committed!), throwsStateError);
    expect(await h.inspect(), after);
    for (final route in [
      'auth/login',
      'orders',
      'native/identity/import?bypass=1',
    ]) {
      expect(await h.rawStatus(route), 423);
    }
  }, timeout: const Timeout(Duration(minutes: 2)));

  for (final kind in [
    'empty',
    'duplicate-account',
    'foreign-account',
    'wrong-contract',
  ]) {
    test('explicit selection rejects $kind before any key transport', () async {
      final parent = await h.parent(),
          before = h.x.native.process.requests.length;
      final selected = switch (kind) {
        'empty' => <String, String>{},
        'duplicate-account' => {
          'cash': NativeDefinitionFixture.inventory,
          'inventory_transit': NativeDefinitionFixture.inventory,
        },
        'foreign-account' => {'assets': 'foreign-company:account'},
        _ => {'cash': NativeDefinitionFixture.root},
      };
      await expectLater(
        h.x.native.service.previewAccountKeys(parent, selected),
        throwsStateError,
      );
      expect(h.x.native.process.requests.length, before);
      expect((await h.inspect())['receipts'], 0);
    });
  }
  for (final kind in ['cancel', 'company', 'source-definition', 'credential']) {
    test(
      'pending real review rejects changed $kind before commit transport',
      () async {
        final parent = await h.parent(),
            review = await h.x.native.service.previewAccountKeys(
              parent,
              h.selection,
            );
        final before = h.x.native.process.requests.length;
        if (kind == 'cancel') h.x.native.service.cancelReview();
        if (kind == 'company') {
          h.x.native.container
              .read(selectedCompanyProvider.notifier)
              .select('other-company');
        }
        if (kind == 'source-definition') {
          final store = h.x.native.scope.store;
          store.put(
            type: 'ledger_account',
            id: NativeDefinitionFixture.root,
            payload: {
              ...store.get('ledger_account', NativeDefinitionFixture.root)!,
              'name_en': 'Changed after review',
            },
          );
        }
        if (kind == 'credential') {
          h.x.native.scope.storage.credential = null;
        }
        await expectLater(
          h.x.native.service.confirmAccountKeys(review),
          throwsStateError,
        );
        expect(h.x.native.process.requests.length, before);
        expect((await h.inspect())['receipts'], 0);
      },
    );
  }
  for (final kind in [
    'scope',
    'source-hash',
    'target-hash',
    'deltas',
    'count',
    'expiry',
    'preflight-consent',
  ]) {
    test(
      'client refuses $kind in authenticated key-review payload without commit',
      () async {
        final parent = await h.parent();
        h.transform = (value) async {
          if (value['protocol'] == 'native-account-keys-review2-v1') {
            if (kind == 'scope') value['workspace_id'] = '0' * 64;
            if (kind == 'source-hash') value['source_hash'] = '0' * 64;
            if (kind == 'target-hash') value['target_hash'] = 'invalid';
            if (kind == 'deltas') {
              (value['deltas'] as List).first['account_id'] = 'foreign';
            }
            if (kind == 'count') value['changed_count'] = 1000;
            if (kind == 'expiry') value['expires_at'] = 0;
          }
          if (kind == 'preflight-consent' &&
              value['protocol'] == 'native-account-keys-approval1-v1') {
            value['human_approval_recorded'] = true;
          }
          return value;
        };
        await expectLater(
          h.x.native.service.previewAccountKeys(parent, h.selection),
          throwsStateError,
        );
        expect(h.committed, isNull);
        expect((await h.inspect())['receipts'], 0);
      },
    );
  }
  test(
    'actual HTTP audit failure rolls all selected keys, receipt and audit back',
    () async {
      final review = await h.x.native.service.previewAccountKeys(
        await h.parent(),
        h.selection,
      );
      final before = await h.inspect();
      await h.metadata({'action': 'fail-audit'});
      await expectLater(
        h.x.native.service.confirmAccountKeys(review),
        throwsStateError,
      );
      expect(await h.inspect(), before);
    },
  );
  test(
    'owner suspended on server after preflight cannot bind selected keys',
    () async {
      final review = await h.x.native.service.previewAccountKeys(
        await h.parent(),
        h.selection,
      );
      await h.metadata({'action': 'suspend-owner', 'ownerId': localScopeOwner});
      await expectLater(
        h.x.native.service.confirmAccountKeys(review),
        throwsStateError,
      );
      final after = await h.inspect();
      expect(after['receipts'], 0);
      expect(after['audits'], 0);
    },
  );
  test('explicit plan wire contract never derives keys from local roles or mutates the selection', () async {
    final parent = await h.parent(),
        selected = Map<String, String>.of(h.selection);
    final source = jsonEncode(parent.definitions!.manifest);
    final result = nativeAccountKeyBindings(
      parent.definitions!,
      localScopeCompany,
      selected,
    );
    expect(result.map((b) => b['key']), ['assets', 'inventory_transit']);
    expect(result.every((b) => b['expected']['sourceKey'] == null), true);
    expect(selected, h.selection);
    expect(jsonEncode(parent.definitions!.manifest), source);
  });
  test('sealed accounting endpoint rejects browser origins, missing private frame, tampered MAC and legacy approval without metadata writes', () async {
    final parent = await h.parent();
    await h.x.native.service.previewAccountKeys(parent, h.selection);
    final first = h.x.native.process.requests.firstWhere(
      (r) => r['protocol'] == 'native-account-keys-review1-v1',
    );
    final before = await h.inspect();
    for (final headers in [
      <String, String>{},
      {
        'x-alaber-private-import': 'sealed-v1',
        'Origin': 'https://attacker.invalid',
      },
      {'x-alaber-private-import': 'sealed-v1', 'sec-fetch-site': 'same-origin'},
    ]) {
      expect(
        await h.rawStatus(
          'native/identity/import',
          payload: first,
          headers: headers,
        ),
        423,
      );
    }
    expect(
      await h.rawStatus(
        'native/identity/import',
        payload: first,
        badMac: true,
        headers: {'x-alaber-private-import': 'sealed-v1'},
      ),
      423,
    );
    final legacy = {...first, 'protocol': 'native-account-keys-approval1-v1'};
    await expectLater(h.send(legacy), throwsStateError);
    expect(await h.inspect(), before);
  });
  test('paged real review reconstructs full UTF-8 deltas under unchanged 4096/8192 bounds before one-owner consent', () async {
    await h.close();
    final selected = <String, String>{};
    h = NativeAccountKeyLiveFixture(
      configure: (x) {
        var i = 0;
        for (final entry in nativeAccountKeyContracts.entries) {
          final id = '$localScopeCompany:wide-${i++}', c = entry.value;
          selected[entry.key] = id;
          x.native.scope.store.put(
            type: 'ledger_account',
            id: id,
            payload: {
              'id': id,
              '_company': localScopeCompany,
              'code': '${20000 + i}',
              'name_ar': 'ح' * 120,
              'name_en': 'N' * 180,
              'account_type': c.$1,
              'normal_balance': c.$2,
              'parent_account_id': null,
              'is_posting': c.$3 ? 1 : 0,
              'is_active': 1,
              'currencies': 'USD,YER',
              'currency_mode': 'multi',
              'role': 'not-a-server-key',
            },
          );
        }
      },
    );
    await h.initialize();
    final parent = await h.parent(), before = await h.inspect();
    final review = await h.x.native.service.previewAccountKeys(
      parent,
      selected,
    );
    final pages = h.x.native.process.requests
        .where((r) => r['protocol'] == 'native-account-keys-review-page-v1')
        .toList();
    expect(pages.length, greaterThan(1));
    expect(review.deltas.length, nativeAccountKeyContracts.length);
    expect(await h.inspect(), before);
    final receipt = await h.x.native.service.confirmAccountKeys(review);
    expect(receipt['changed_count'], selected.length);
    expect((await h.inspect())['receipts'], 1);
  });
  for (final field in [
    'bindings',
    'approval2_command_hash',
    'source_hash',
    'target_hash',
    'authority_activated',
    'owner_approvals_required',
  ]) {
    test(
      'tampered committed $field receipt is unconfirmed, never automatically retried or treated as server rollback',
      () async {
        final review = await h.x.native.service.previewAccountKeys(
          await h.parent(),
          h.selection,
        );
        h.transform = (value) async {
          if (value['protocol'] == 'native-account-keys-approval2-v1') {
            if (field == 'bindings') {
              value[field] = [];
            } else if (field == 'authority_activated') {
              value[field] = true;
            } else if (field == 'owner_approvals_required') {
              value[field] = 2;
            } else {
              value[field] = '0' * 64;
            }
          }
          return value;
        };
        await expectLater(
          h.x.native.service.confirmAccountKeys(review),
          throwsStateError,
        );
        final after = await h.inspect();
        // The atomic server commit happened; the client must report uncertainty.
        expect(after['receipts'], 1);
        expect(after['audits'], 1);
        final attempts = h.x.native.process.requests
            .where((r) => r['protocol'] == 'native-account-keys-approval2-v1')
            .length;
        await expectLater(
          h.x.native.service.confirmAccountKeys(review),
          throwsStateError,
        );
        expect(
          h.x.native.process.requests
              .where((r) => r['protocol'] == 'native-account-keys-approval2-v1')
              .length,
          attempts,
        );
        expect((after['business'] as Map).values.every((n) => n == 0), true);
      },
    );
  }
}

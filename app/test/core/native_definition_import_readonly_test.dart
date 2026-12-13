import 'dart:async';
import 'dart:convert';

import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/features/account/native_definition_manifest.dart';
import 'package:flutter_test/flutter_test.dart';

import 'native_definition_test_support.dart';
import 'workspace_scope_test_support.dart';

void main() {
  late NativeDefinitionFixture x;
  setUp(() async {
    x = NativeDefinitionFixture();
    await x.initialize();
  });
  tearDown(() => x.close());
  test('explicit company/inventory mapping projects original IDs, currencies and raw role metadata without local writes', () async {
    final db = x.native.scope.f.db,
        before = x.native.scope.f.db.entityRecords('ledger_account');
    final review = await x.preview();
    expect(x.native.process.requests, isEmpty);
    final d = review.definitions!;
    expect(d.companies, 1);
    expect(d.accounts, 2);
    expect(d.warehouses, 1);
    final value = jsonDecode(utf8.decode(d.bytes));
    expect(value['companies'][0]['id'], localScopeCompany);
    expect(value['companies'][0]['code'], 'OWNER-CODE');
    expect(
      value['warehouses'][0]['inventoryAccountId'],
      NativeDefinitionFixture.inventory,
    );
    expect(
      (value['accounts'] as List).any(
        (a) => a['source']['role'] == 'inventory_main',
      ),
      true,
    );
    expect(
      (value['accounts'] as List).every((a) => a['systemKey'] == null),
      true,
      reason: 'role labels are not guessed server system keys',
    );
    final result = await x.native.service.confirm(review);
    expect(result['definitions_imported'], true);
    expect(result['grants_permissions'], false);
    expect(db.entityRecords('ledger_account'), before);
    expect(db.pendingSyncCount(), 0);
    expect(db.requiresRestoreReview, false);
    expect(
      x.native.scope.store.get('company', localScopeCompany)!['local_only'],
      true,
    );
    expect(x.native.process.requests.map((r) => r['protocol']).toList(), [
      'native-definition-status-v1',
      'native-definition-chunk-v1',
      'native-definition-commit-v1',
    ]);
    expect(x.native.scope.f.adapter.seen, isEmpty);
  });
  for (final missing in ['code', 'inventory', 'wrong-company']) {
    test('$missing cannot be silently invented or guessed', () async {
      final mapping = NativeDefinitionMapping(
        companyCodes: missing == 'code'
            ? {}
            : {localScopeCompany: 'OWNER-CODE'},
        inventoryAccounts: missing == 'inventory'
            ? {}
            : {
                localScopeWarehouse: missing == 'wrong-company'
                    ? 'other-company:account'
                    : NativeDefinitionFixture.inventory,
              },
      );
      await expectLater(x.preview(override: mapping), throwsStateError);
      expect(x.native.process.requests, isEmpty);
    });
  }
  for (final source in ['company', 'ledger_account', 'warehouse']) {
    test(
      'changed $source invalidates pending approval before sending any chunk',
      () async {
        final review = await x.preview();
        final id = source == 'company'
            ? localScopeCompany
            : source == 'warehouse'
            ? localScopeWarehouse
            : NativeDefinitionFixture.inventory;
        final original = x.native.scope.store.get(source, id)!;
        x.native.scope.store.put(
          type: source,
          id: id,
          payload: {...original, 'name_ar': 'اسم معدل'},
        );
        await expectLater(x.native.service.confirm(review), throwsStateError);
        expect(x.native.process.requests, isEmpty);
      },
    );
  }
  test('lost chunk acknowledgment resumes from server indices with identical hash and no resent chunk', () async {
    var dropped = false;
    x.native.process.respond = (payload, current) async {
      final response = x.respond(payload);
      if (payload['protocol'] == 'native-definition-chunk-v1' && !dropped) {
        dropped = true;
        throw StateError('lost_chunk_ack');
      }
      return response;
    };
    final original = await x.preview();
    await expectLater(x.native.service.confirm(original), throwsStateError);
    expect(x.committed, false);
    final retry = await x.preview();
    expect(retry.definitions!.hash, original.definitions!.hash);
    await x.native.service.confirm(retry);
    expect(x.committed, true);
    expect(
      x.native.process.requests.where(
        (p) => p['protocol'] == 'native-definition-chunk-v1',
      ),
      hasLength(1),
    );
  });
  test('discarded commit reply is recovered by same transfer and commit without duplicate staging', () async {
    var dropped = false;
    x.native.process.respond = (payload, current) async {
      final r = x.respond(payload);
      if (payload['protocol'] == 'native-definition-commit-v1' && !dropped) {
        dropped = true;
        throw StateError('lost_commit_ack');
      }
      return r;
    };
    final initial = await x.preview();
    await expectLater(x.native.service.confirm(initial), throwsStateError);
    expect(x.committed, true);
    final retry = await x.preview();
    expect(retry.definitions!.transferId, initial.definitions!.transferId);
    await x.native.service.confirm(retry);
    expect(
      x.native.process.requests.where(
        (p) => p['protocol'] == 'native-definition-chunk-v1',
      ),
      hasLength(1),
    );
    expect(
      x.native.process.requests.where(
        (p) => p['protocol'] == 'native-definition-commit-v1',
      ),
      hasLength(2),
    );
  });
  for (final field in [
    'manifest_hash',
    'chunk_index',
    'chunk_hash',
    'canonical_committed',
  ]) {
    test('malformed chunk $field prevents canonical commit', () async {
      x.native.process.respond = (payload, current) async {
        final r = x.respond(payload);
        if (payload['protocol'] == 'native-definition-chunk-v1') {
          r[field] = field == 'chunk_index'
              ? 99
              : field == 'canonical_committed'
              ? true
              : 'forged';
        }
        return r;
      };
      final review = await x.preview();
      await expectLater(x.native.service.confirm(review), throwsStateError);
      expect(x.committed, false);
      expect(
        x.native.process.requests.where(
          (p) => p['protocol'] == 'native-definition-commit-v1',
        ),
        isEmpty,
      );
    });
  }
  test(
    'warehouse context changes during status await cannot send a chunk',
    () async {
      final entered = Completer<void>(), release = Completer<void>();
      x.native.process.respond = (payload, current) async {
        entered.complete();
        await release.future;
        return x.respond(payload);
      };
      final review = await x.preview();
      final pending = x.native.service.confirm(review);
      final rejected = expectLater(pending, throwsStateError);
      await entered.future;
      x.native.container
          .read(selectedWarehouseProvider.notifier)
          .select('another-warehouse');
      release.complete();
      await rejected;
      expect(x.native.process.requests, hasLength(1));
      expect(x.staged, isEmpty);
    },
  );
  test('large local chart is split into bounded payloads with no dropped account or invented balance', () async {
    final store = x.native.scope.store,
        leaf = x.native.scope.store.get(
          'ledger_account',
          NativeDefinitionFixture.inventory,
        )!;
    for (var i = 0; i < 1500; i++) {
      store.put(
        type: 'ledger_account',
        id: '$localScopeCompany:extra-$i',
        payload: {
          ...leaf,
          'id': '$localScopeCompany:extra-$i',
          'code': 'EXTRA-$i',
          'note': 'preserved-neutral-definition-' * 8,
        },
      );
    }
    final review = await x.preview();
    expect(review.definitions!.accounts, 1502);
    expect(review.definitions!.bytes.length, greaterThan(512 * 1024));
    await x.native.service.confirm(review);
    expect(x.staged.length, review.definitions!.chunkCount);
    for (final p in x.staged.values) {
      expect(
        base64Decode(p['chunkBase64'] as String).length,
        lessThanOrEqualTo(65536),
      );
    }
    expect(x.native.scope.f.db.entityRecords('order'), isEmpty);
    expect(x.native.scope.f.db.pendingSyncCount(), 0);
  });
}

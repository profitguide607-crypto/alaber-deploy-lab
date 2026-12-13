import 'package:flutter_test/flutter_test.dart';

import 'native_cost_center_test_support.dart';
import 'native_definition_test_support.dart';
import 'workspace_scope_test_support.dart';

void main() {
  late NativeDefinitionFixture x;
  setUp(() async {
    x = NativeDefinitionFixture();
    await x.initialize();
  });
  tearDown(() => x.close());
  test('center-free definitions retain v1 shape; costs extend the existing transfer only when present', () async {
    final first = await x.preview();
    expect(
      first.definitions!.manifest['protocol'],
      'native-definition-manifest-v1',
    );
    expect(first.definitions!.manifest.containsKey('costCenters'), false);
    expect(first.definitions!.costCenters, 0);
    seedNativeCostCenters(x);
    final next = await x.preview();
    expect(
      next.definitions!.manifest['protocol'],
      'native-definition-manifest-v2',
    );
    expect(next.definitions!.costCenters, 2);
    final original = x.native.scope.f.db.entityRecords('cost_center');
    await x.native.service.confirm(next);
    expect(x.committed, true);
    expect(x.native.scope.f.db.entityRecords('cost_center'), original);
    expect(x.native.scope.f.db.entityRecords('cost_access'), isEmpty);
    expect(x.native.scope.f.db.pendingSyncCount(), 0);
    expect(
      x.native.scope.store.get('company', localScopeCompany)!['local_only'],
      true,
    );
  });
  for (final invalid in [
    'cycle',
    'missing-parent',
    'inactive-parent',
    'duplicate-code',
    'wrong-type',
    'long-code',
    'short-name',
    'pending',
    'numeric-pending',
    'ambiguous-pending',
    'scope-conflict',
    'foreign-primary-scope',
    'missing-branch',
    'wrong-branch-type',
  ]) {
    test('center $invalid requires review before any transfer', () async {
      seedNativeCostCenters(x);
      final store = x.native.scope.store;
      var id = nativeDepartmentId;
      var update = <String, dynamic>{};
      switch (invalid) {
        case 'cycle':
          id = nativeBranchId;
          update = {'parent_id': nativeDepartmentId};
          break;
        case 'missing-parent':
          update = {'parent_id': 'missing'};
          break;
        case 'inactive-parent':
          id = nativeBranchId;
          update = {'is_active': 0};
          break;
        case 'duplicate-code':
          update = {'code': 'BRANCH'};
          break;
        case 'wrong-type':
          update = {'center_type': 'manager'};
          break;
        case 'long-code':
          update = {'code': 'x' * 33};
          break;
        case 'short-name':
          update = {'name_ar': 'x'};
          break;
        case 'pending':
          update = {'local_pending': true};
          break;
        case 'numeric-pending':
          update = {'local_pending': 1};
          break;
        case 'ambiguous-pending':
          update = {'local_pending': 'unknown'};
          break;
        case 'scope-conflict':
          update = {'company_id': 'another-company'};
          break;
        case 'foreign-primary-scope':
          update = {'_company': 'another-company'};
          break;
        case 'missing-branch':
          store.put(
            type: 'warehouse',
            id: localScopeWarehouse,
            payload: {
              ...store.get('warehouse', localScopeWarehouse)!,
              'cost_center_id': 'missing',
            },
          );
          break;
        case 'wrong-branch-type':
          id = nativeBranchId;
          update = {'center_type': 'department'};
          break;
      }
      if (update.isNotEmpty) {
        store.put(
          type: 'cost_center',
          id: id,
          payload: {...store.get('cost_center', id)!, ...update},
        );
      }
      await expectLater(x.preview(), throwsStateError);
      expect(x.native.process.requests, isEmpty);
    });
  }
  test('cost center change invalidates prior owner consent without sending a request', () async {
    seedNativeCostCenters(x);
    final review = await x.preview(), store = x.native.scope.store;
    store.put(
      type: 'cost_center',
      id: nativeBranchId,
      payload: {
        ...store.get('cost_center', nativeBranchId)!,
        'name_ar': 'اسم محدث',
      },
    );
    await expectLater(x.native.service.confirm(review), throwsStateError);
    expect(x.native.process.requests, isEmpty);
  });
  for (final missing in [false, true]) {
    test(
      'missing=$missing center receipt count cannot publish success',
      () async {
        seedNativeCostCenters(x);
        final review = await x.preview();
        x.native.process.respond = (command, current) async {
          final r = x.respond(command);
          if (command['protocol'] == 'native-definition-commit-v1') {
            if (missing) {
              r.remove('imported_cost_centers');
            } else {
              r['imported_cost_centers'] = 99;
            }
          }
          return r;
        };
        await expectLater(x.native.service.confirm(review), throwsStateError);
        expect(x.native.scope.f.db.pendingSyncCount(), 0);
      },
    );
  }
  test('missing commit reply is recoverable only by fresh verification and the identical v2 transfer key', () async {
    seedNativeCostCenters(x);
    final review = await x.preview();
    x.native.process.respond = (command, current) async {
      final r = x.respond(command);
      if (command['protocol'] == 'native-definition-commit-v1') {
        throw StateError('lost_ack');
      }
      return r;
    };
    await expectLater(x.native.service.confirm(review), throwsStateError);
    x.native.process.respond = (command, current) async => x.respond(command);
    final next = await x.preview();
    expect(next.definitions!.hash, review.definitions!.hash);
    expect((await x.native.service.confirm(next))['imported_cost_centers'], 2);
  });
  test(
    'deep neutral center graph is iterative and keeps original identifiers',
    () async {
      seedNativeCostCenters(x);
      final store = x.native.scope.store,
          base = store.get('cost_center', nativeDepartmentId)!;
      for (var i = 0; i < 1500; i++) {
        final id = '$localScopeCompany:extra-$i';
        store.put(
          type: 'cost_center',
          id: id,
          payload: {
            ...base,
            'id': id,
            'code': 'DEPT-$i',
            'parent_id': i == 0
                ? nativeBranchId
                : '$localScopeCompany:extra-${i - 1}',
          },
        );
      }
      final review = await x.preview();
      expect(review.definitions!.costCenters, 1502);
      expect(x.native.process.requests, isEmpty);
    },
  );
}

@Tags(['integration-live'])
library;

import 'package:app/features/account/native_identity_import_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'native_account_key_live_support.dart';
import 'native_definition_test_support.dart';
import 'workspace_scope_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late NativeAccountKeyLiveFixture h;
  setUp(() async {
    h = NativeAccountKeyLiveFixture(fullApp: true);
    await h.initialize();
  });
  tearDown(() => h.close());
  void rename(String type, String id, String name) {
    final store = h.x.native.scope.store;
    store.put(
      type: type,
      id: id,
      payload: {...store.get(type, id)!, 'name_en': name},
    );
  }

  Future<void> boundKeys() async {
    final review = await h.x.native.service.previewAccountKeys(
      await h.parent(),
      h.selection,
    );
    await h.x.native.service.confirmAccountKeys(review);
  }

  test('full quarantined AppModule boots approved schema and actual key-to-definition overlay reconciles over Dart sealed HTTP', () async {
    await boundKeys();
    rename('company', localScopeCompany, 'Explicit revised company');
    rename(
      'ledger_account',
      NativeDefinitionFixture.inventory,
      'Explicit revised inventory',
    );
    final db = h.x.native.scope.f.db;
    final localBefore = db.entityRecords('ledger_account'),
        before = await h.inspect();
    final review = await h.x.native.service.previewDefinitionReconciliation(
      await h.parent(),
    );
    expect(review.changedRecords, 2);
    expect((await h.inspect())['definition_receipts'], 0);
    final receipt = await h.x.native.service.confirmDefinitionReconciliation(
      review,
    );
    expect(receipt['authority_activated'], false);
    expect(receipt['definitions_reconciled'], true);
    final after = await h.inspect();
    expect(after['schema'], h.bootSchema);
    expect(after['has_083'], true);
    expect(after['deferred'], isEmpty);
    expect(after['definition_receipts'], 1);
    expect(after['definition_audits'], 1);
    expect(after['receipts'], before['receipts']);
    expect(after['keys'], before['keys']);
    expect(
      (after['accounts'] as List).firstWhere(
        (r) => r['id'] == NativeDefinitionFixture.inventory,
      )['name_en'],
      'Explicit revised inventory',
    );
    expect((after['business'] as Map).values.every((n) => n == 0), true);
    expect(db.entityRecords('ledger_account'), localBefore);
    expect(db.pendingSyncCount(), 0);
    for (final path in ['orders', 'auth/login', 'sync/push', 'payments']) {
      expect(await h.rawStatus(path), 423);
    }
    await expectLater(
      h.x.native.service.confirmDefinitionReconciliation(review),
      throwsStateError,
    );
  });
  test('two real definition revisions keep original import and keys intact and latest state is a no-op', () async {
    await boundKeys();
    for (var i = 1; i <= 2; i++) {
      rename(
        'ledger_account',
        NativeDefinitionFixture.inventory,
        'Approved inventory revision $i',
      );
      final review = await h.x.native.service.previewDefinitionReconciliation(
        await h.parent(),
      );
      expect(review.changedRecords, 1);
      await h.x.native.service.confirmDefinitionReconciliation(review);
    }
    final none = await h.x.native.service.previewDefinitionReconciliation(
      await h.parent(),
    );
    expect(none.changedRecords, 0);
    await expectLater(
      h.x.native.service.confirmDefinitionReconciliation(none),
      throwsStateError,
    );
    final state = await h.inspect();
    expect(state['definition_receipts'], 2);
    expect(state['definition_audits'], 2);
    expect(state['has_083'], true);
    expect((state['business'] as Map).values.every((n) => n == 0), true);
  });
  test('full AppModule definition audit failure rolls keys-preserving metadata and receipt back', () async {
    await boundKeys();
    rename(
      'ledger_account',
      NativeDefinitionFixture.inventory,
      'Pending explicit revision',
    );
    final review = await h.x.native.service.previewDefinitionReconciliation(
      await h.parent(),
    );
    final before = await h.inspect();
    await h.metadata({'action': 'fail-definition-audit'});
    await expectLater(
      h.x.native.service.confirmDefinitionReconciliation(review),
      throwsStateError,
    );
    expect(await h.inspect(), before);
  });
}

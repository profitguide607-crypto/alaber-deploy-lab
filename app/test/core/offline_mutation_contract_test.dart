import 'dart:io';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/offline_repository_support.dart';
import 'package:app/core/local_offline/offline_mutation_contract.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('queues atomically under user/company/warehouse scope', () {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(database.close);
    final support = OfflineRepositorySupport(database);
    final scope = OfflineMutationScope(
      userId: 'user-1',
      companyId: 'company-1',
      warehouseId: 'warehouse-1',
    );
    final receipt = support.queueMutation(
      OfflineMutationCommand(
        entityType: 'inventory_movement',
        entityId: 'adjustment-1',
        operation: 'create',
        operationId: 'stable-operation-1',
        payload: const {'quantity': 3, 'variantId': 'variant-1'},
        scope: scope,
      ),
    );

    expect(receipt.operationId, 'stable-operation-1');
    expect(receipt.version, 1);
    expect(receipt.requestHash, hasLength(64));
    expect(
      support.store.getScoped(
        'inventory_movement',
        scope.key,
        'adjustment-1',
      )?['quantity'],
      3,
    );
    final pending = database.pendingSyncOperations();
    expect(pending, hasLength(1));
    expect(pending.single.id, 'stable-operation-1');
    expect(pending.single.entityId, receipt.entityId);
    expect(pending.single.requestHash, receipt.requestHash);
  });

  test('replaying identical operation id is idempotent and payload reuse is rejected', () {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(database.close);
    final support = OfflineRepositorySupport(database);
    final scope = OfflineMutationScope(userId: 'user-1', companyId: 'company-1');
    OfflineMutationCommand command() => OfflineMutationCommand(
      entityType: 'order',
      entityId: 'order-1',
      operation: 'create',
      operationId: 'stable-order-create-1',
      payload: const {'totalMinor': 1000},
      scope: scope,
    );

    final first = support.queueMutation(command());
    final replay = support.queueMutation(command());

    expect(replay.version, first.version);
    expect(replay.requestHash, first.requestHash);
    expect(database.pendingSyncCount(), 1);
    expect(
      support.store.getScoped('order', scope.key, 'order-1')?['totalMinor'],
      1000,
    );
    database.markSyncResult('stable-order-create-1', status: 'applied');
    final appliedReplay = support.queueMutation(command());
    expect(appliedReplay.version, first.version);
    expect(database.pendingSyncCount(), 0);

    expect(
      () => support.queueMutation(
        OfflineMutationCommand(
          entityType: 'order',
          entityId: 'order-1',
          operation: 'create',
          operationId: 'stable-order-create-1',
          payload: const {'totalMinor': 2000},
          scope: scope,
        ),
      ),
      throwsStateError,
    );
    expect(database.pendingSyncCount(), 0);
    expect(
      support.store.getScoped('order', scope.key, 'order-1')?['totalMinor'],
      1000,
    );
  });

  test('the same entity id remains isolated across companies and users', () {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(database.close);
    final support = OfflineRepositorySupport(database);
    final scopeA = OfflineMutationScope(userId: 'user-1', companyId: 'company-a');
    final scopeB = OfflineMutationScope(userId: 'user-1', companyId: 'company-b');

    final a = support.queueMutation(
      OfflineMutationCommand(
        entityType: 'order',
        entityId: 'same-id',
        operation: 'create',
        operationId: 'order-a',
        payload: const {'company': 'a'},
        scope: scopeA,
      ),
    );
    final b = support.queueMutation(
      OfflineMutationCommand(
        entityType: 'order',
        entityId: 'same-id',
        operation: 'create',
        operationId: 'order-b',
        payload: const {'company': 'b'},
        scope: scopeB,
      ),
    );

    expect(a.entityId, isNot(b.entityId));
    expect(a.requestHash, isNot(b.requestHash));
    expect(
      support.store.getScoped('order', scopeA.key, 'same-id')?['company'],
      'a',
    );
    expect(
      support.store.getScoped('order', scopeB.key, 'same-id')?['company'],
      'b',
    );
    expect(database.pendingSyncCount(), 2);
  });

  test('local projection and outbox survive closing and reopening SQLite', () {
    final path =
        '${Directory.systemTemp.path}/alaber-offline-contract-${DateTime.now().microsecondsSinceEpoch}.sqlite';
    final first = LocalDatabase.inMemoryForTest(sqlite3.open(path));
    final support = OfflineRepositorySupport(first);
    final scope = OfflineMutationScope(userId: 'user-1', companyId: 'company-1');
    support.queueMutation(
      OfflineMutationCommand(
        entityType: 'order',
        entityId: 'order-persisted',
        operation: 'create',
        operationId: 'persisted-operation',
        payload: const {'totalMinor': 2750},
        scope: scope,
      ),
    );
    first.close();

    final reopened = LocalDatabase.inMemoryForTest(sqlite3.open(path));
    addTearDown(() {
      reopened.close();
      for (final suffix in ['', '-shm', '-wal']) {
        final file = File('$path$suffix');
        if (file.existsSync()) file.deleteSync();
      }
    });
    final reopenedSupport = OfflineRepositorySupport(reopened);
    expect(
      reopenedSupport.store.getScoped('order', scope.key, 'order-persisted')?[
        'totalMinor'
      ],
      2750,
    );
    expect(reopened.pendingSyncCount(), 1);
    expect(reopened.pendingSyncOperations().single.id, 'persisted-operation');
  });

  test('scope and idempotency identifiers reject empty/control values', () {
    expect(
      () => OfflineMutationScope(userId: ' ', companyId: 'company-1'),
      throwsArgumentError,
    );
    expect(
      () => OfflineMutationScope(userId: 'user-1', companyId: 'company-1\n'),
      throwsArgumentError,
    );
  });

  test('refuses entity types not explicitly enabled for sync', () {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(database.close);
    final support = OfflineRepositorySupport(database);
    final scope = OfflineMutationScope(userId: 'user-1', companyId: 'company-1');

    for (final type in ['company', 'company_membership']) {
      expect(
        () => support.queueMutation(
          OfflineMutationCommand(
            entityType: type,
            entityId: 'record-1',
            operation: 'upsert',
            operationId: 'blocked-$type',
            payload: const {'value': true},
            scope: scope,
          ),
        ),
        throwsStateError,
      );
    }
    expect(database.pendingSyncCount(), 0);
    expect(database.entityRecords('company_membership'), isEmpty);
  });
}

import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('local entity store keeps records and emits delete operations', () {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(database.close);
    final store = LocalEntityStore(database);

    store.put(
      type: 'product',
      id: 'product-1',
      payload: {'name': 'Local product'},
      version: 1,
    );
    expect(store.get('product', 'product-1')?['name'], 'Local product');
    expect(store.list('product'), hasLength(1));

    store.remove('product', 'product-1', operationId: 'delete-1');
    expect(store.get('product', 'product-1'), isNull);
    expect(database.pendingSyncCount(), 1);
    expect(database.deviceId(), startsWith('device-'));
  });

  test('rejects operation id reuse and preserves pending local data', () {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(database.close);
    final store = LocalEntityStore(database);
    store.putAndQueue(
      type: 'cart_line',
      id: 'line-1',
      payload: {'quantity': 2},
      operationId: 'operation-1',
      requestHash: 'hash-1',
    );
    expect(
      () => store.putAndQueue(
        type: 'cart_line',
        id: 'line-1',
        payload: {'quantity': 9},
        operationId: 'operation-1',
        requestHash: 'hash-9',
      ),
      throwsStateError,
    );
    store.put(
      type: 'cart_line',
      id: 'line-1',
      payload: {'quantity': 99},
    );
    expect(store.get('cart_line', 'line-1')?['quantity'], 2);
  });

  test('scoped keys isolate records and migrate legacy rows without deleting them', () {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(database.close);
    final store = LocalEntityStore(database);
    store.put(type: 'cart_line', id: 'variant-1', payload: {'quantity': 2});
    store.migrateLegacyRecords(const ['cart_line']);

    expect(store.get('cart_line', 'variant-1')?['quantity'], 2);
    expect(
      database.entityRecord(
        'cart_line',
        LocalEntityStore.scopedId(LocalEntityStore.legacyScope, 'variant-1'),
      ),
      isNotNull,
    );
    store.put(type: 'cart_line', id: 'variant-1', scope: 'account=a;company=co-1;warehouse=wh-1', payload: {'quantity': 7});
    expect(store.getScoped('cart_line', 'account=a;company=co-1;warehouse=wh-1', 'variant-1')?['quantity'], 7);
    expect(store.getScoped('cart_line', 'account=b;company=co-1;warehouse=wh-1', 'variant-1'), isNull);
  });
}

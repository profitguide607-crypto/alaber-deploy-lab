import 'package:app/core/authorization/access_registry.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/session/device_identity_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('local customer scopes accept SQLite flags without including server or inactive shops', () {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    final store = LocalEntityStore(db);
    final flags = <String, Object?>{
      'local-bool': true,
      'local-int': 1,
      'remote-bool': false,
      'remote-int': 0,
      'malformed': '1',
      'missing': null,
    };
    for (final e in flags.entries) {
      store.put(
        type: 'company',
        id: e.key,
        payload: {'id': e.key, 'local_only': e.value, 'is_active': true},
      );
    }
    store.put(
      type: 'company',
      id: 'inactive',
      payload: {'id': 'inactive', 'local_only': 1, 'is_active': 0},
    );
    final scopes = DeviceCustomerScopes.forLocalStores(store);
    expect(
      scopes.map((s) => s['companyId']),
      unorderedEquals(['local-bool', 'local-int']),
    );
    for (final scope in scopes) {
      expect(scope['roles'], ['customer']);
      expect(
        scope['permissions'],
        unorderedEquals(deviceCustomerPermissionCeiling),
      );
      expect(scope['permissions'], isNot(contains('companies:manage')));
      expect(scope['permissions'], isNot(contains('payments:write')));
      expect(scope['permissions'], contains('screen:chat'));
    }
    expect(DeviceCustomerScopes.valid(scopes), isTrue);
    expect(db.pendingSyncCount(), 0);
  });
}

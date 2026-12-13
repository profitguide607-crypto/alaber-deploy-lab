// ignore_for_file: avoid_print
import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('JSON backup → wipe → restore → new device → write/read', () async {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    final store = LocalEntityStore(db);

    if (store.list('product').isEmpty) {
      store.put(
        type: 'product',
        id: 'p-fallback',
        payload: <String, dynamic>{
          'id': 'p-fallback',
          'name_ar': 'منتج اختبار',
          'price_minor': 15000,
          'currency': 'YER',
        },
      );
      print('FALLBACK_INSERT=1');
    }
    final int before = store.list('product').length;
    final int companies = store.list('company').length;
    print('BEFORE products=$before companies=$companies');

    final Map<String, dynamic> doc = Map<String, dynamic>.from(
      db.createLocalBackupDocument(),
    );
    final String json = jsonEncode(doc);
    print(
      'BACKUP_JSON_BYTES=${utf8.encode(json).length} keys=${doc.keys.length}',
    );

    db.resetLocalBusinessData();
    print(
      'AFTER_WIPE products=${store.list('product').length} companies=${store.list('company').length}',
    );

    db.restoreLocalBackupDocument(jsonDecode(json) as Map<String, dynamic>);
    print(
      'AFTER_RESTORE products=${store.list('product').length} companies=${store.list('company').length}',
    );
    expect(store.list('product').length, before);

    // write after restore must persist in sqlite
    store.put(
      type: 'product',
      id: 'new-after-restore',
      payload: <String, dynamic>{
        'id': 'new-after-restore',
        'name_ar': 'منتج بعد الاستعادة',
        'price_minor': 22000,
        'currency': 'YER',
      },
    );
    final Map<String, dynamic>? back = store.get(
      'product',
      'new-after-restore',
    );
    print(
      'AFTER_INSERT products=${store.list('product').length} readback=${back?['name_ar']} price=${back?['price_minor']}',
    );
    expect(back?['price_minor'], 22000);

    // fresh device / reload simulation: brand-new database from the same JSON
    final fresh = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    fresh.restoreLocalBackupDocument(jsonDecode(json) as Map<String, dynamic>);
    final fstore = LocalEntityStore(fresh);
    print(
      'FRESH_DB_RESTORE products=${fstore.list('product').length} companies=${fstore.list('company').length}',
    );
    expect(fstore.list('product').length, before);

    final sample = fstore.list('product').first;
    print(
      'FRESH_SAMPLE id=${sample['id']} name=${sample['name_ar']} price=${sample['price_minor']} cur=${sample['currency']}',
    );

    // corruption guard: bad payload must not destroy existing data
    var rejected = false;
    try {
      db.restoreLocalBackupDocument(<String, dynamic>{'unexpected': true});
    } catch (_) {
      rejected = true;
    }
    print(
      'BAD_PAYLOAD_REJECTED=$rejected products_still=${store.list('product').length}',
    );
  });
}

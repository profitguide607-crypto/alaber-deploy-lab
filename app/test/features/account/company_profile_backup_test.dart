import 'dart:convert';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/account/company_profile_backup.dart';
import 'package:app/features/account/local_data_backup_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

Future<T> maintenance<T>(LocalDatabase db, Future<T> Function() work) async {
  final lease = db.beginMaintenance();
  try {
    return await db.runMaintenanceWork(lease, work);
  } finally {
    db.endMaintenance(lease);
  }
}

void main() {
  const backup = CompanyProfileBackup();
  const password = 'profile-fixture-only-passphrase';
  const crypto = LocalDataBackupService();
  late LocalDatabase db;
  late LocalEntityStore store;

  setUp(() {
    db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    store = LocalEntityStore(db);
    db.deviceId();
    for (final id in ['a', 'b']) {
      store.put(
        type: 'company',
        id: id,
        payload: {
          'id': id,
          'local_only': true,
          'name_ar': 'name-$id',
          'currency': id == 'a' ? 'YER' : 'SAR',
          'address_line': 'address-$id',
          'private_unknown_field': 'DO-NOT-EXPORT-$id',
        },
      );
    }
    store.put(type: 'order', id: 'order-a', payload: {'company_id': 'a'});
  });
  tearDown(() => db.close());

  test(
    'encrypted scope excludes other company and preserves business data',
    () async {
      final bytes = await maintenance(
        db,
        () => backup.export(db, 'a', password),
      );
      expect(utf8.decode(bytes), isNot(contains('address-a')));
      final plain = await crypto.decryptDocument(bytes, password);
      expect(plain['companyId'], 'a');
      expect(jsonEncode(plain), isNot(contains('address-b')));
      expect(jsonEncode(plain), isNot(contains('DO-NOT-EXPORT')));
      expect(jsonEncode(plain), isNot(contains('order-a')));
      store.put(
        type: 'company',
        id: 'a',
        payload: {
          ...store.get('company', 'a')!,
          'address_line': 'new address',
          'addressLine': 'new address',
        },
      );
      store.put(
        type: 'company_profile',
        id: 'a',
        payload: {
          'company_id': 'a',
          'addressLine': 'new address',
          'logo_url': 'untouched',
        },
      );
      final other = db.entityRecord('company', 'b');
      final order = db.entityRecord('order', 'order-a');
      await maintenance(
        db,
        () => backup.restore(db, 'a', bytes, password, isCurrent: () => true),
      );
      expect(store.get('company', 'a')?['address_line'], 'address-a');
      expect(store.get('company', 'a')?['currency'], 'YER');
      expect(store.get('company', 'a')?['addressLine'], 'address-a');
      expect(store.get('company_profile', 'a')?['addressLine'], 'address-a');
      expect(store.get('company_profile', 'a')?['logo_url'], 'untouched');
      expect(db.entityRecord('company', 'b'), other);
      expect(db.entityRecord('order', 'order-a'), order);
    },
  );

  test(
    'wrong scope, stale context and different device leave records unchanged',
    () async {
      final bytes = await maintenance(
        db,
        () => backup.export(db, 'a', password),
      );
      final before = db.createLocalBackupDocument()['tables'];
      Future<void> reject(
        String company,
        String message, {
        bool current = true,
      }) => expectLater(
        maintenance(
          db,
          () => backup.restore(
            db,
            company,
            bytes,
            password,
            isCurrent: () => current,
          ),
        ),
        throwsA(isA<StateError>().having((e) => e.message, 'message', message)),
      );
      await reject('b', 'company_profile_backup_company_mismatch');
      await reject(
        'a',
        'company_profile_backup_context_changed',
        current: false,
      );
      db.setSyncMetadata('device_id', 'different-device');
      await reject('a', 'company_profile_backup_device_mismatch');
      expect(db.createLocalBackupDocument()['tables'], before);
    },
  );
}

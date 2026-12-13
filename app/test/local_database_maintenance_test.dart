import 'dart:convert';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/local_offline/local_offline_seed.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

String _legacyCompanyId(String opaqueId) => utf8.decode(base64Decode(opaqueId));

void main() {
  test(
    'reset keeps device identity and app settings but clears mutable data',
    () {
      final rawDatabase = sqlite3.openInMemory();
      final database = LocalDatabase.inMemoryForTest(rawDatabase);
      addTearDown(database.close);

      database.setSyncMetadata('device_id', 'device-test');
      database.setSyncMetadata('cursor', 'server-cursor');
      database.setSyncMetadata('local_workspace_import_v1', 'complete');
      database.setAppSetting('language', 'ar');
      database.upsertEntityRecord(
        entityType: 'session_user',
        entityId: 'user-1',
        version: 1,
        payload: const {'id': 'user-1'},
      );
      database.upsertEntityRecord(
        entityType: 'order',
        entityId: 'order-1',
        version: 1,
        payload: const {'id': 'order-1'},
      );
      database.writeJsonCache('catalog', const {
        'items': [1],
      });
      database.enqueueSyncOperation(
        operationId: 'operation-1',
        entityType: 'order',
        entityId: 'order-1',
        operation: 'upsert',
        payload: const {'id': 'order-1'},
        requestHash: 'hash-1',
      );
      database.recordSyncConflict(
        conflictId: 'conflict-1',
        operationId: 'operation-1',
        entityType: 'order',
        entityId: 'order-1',
        local: const {'value': 'local'},
        remote: const {'value': 'remote'},
        reason: 'test',
      );

      database.resetLocalBusinessData();

      expect(database.syncMetadata('device_id'), 'device-test');
      expect(database.syncMetadata('local_workspace_import_v1'), 'complete');
      expect(database.syncMetadata('cursor'), isNull);
      expect(database.appSetting('language'), 'ar');
      expect(database.entityRecord('session_user', 'user-1'), isNotNull);
      expect(database.entityRecord('order', 'order-1'), isNull);
      expect(database.pendingSyncCount(), 0);
      expect(database.syncConflict('conflict-1'), isNull);
      expect(database.readJsonCache('catalog'), isNull);
    },
  );

  test(
    'session startup preserves existing local catalog and business data',
    () async {
      final companyA = _legacyCompanyId('Y29tcGFueS1hbGFiZXI=');
      final companyB = _legacyCompanyId('Y29tcGFueS1ub3ZhY2xlYXI=');
      final legacyCompanyToken = utf8.decode(base64Decode('YWxhYmVy'));
      final legacyImportKey = 'local_workspace_${legacyCompanyToken}_import_v1';
      final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      addTearDown(database.close);
      database.upsertEntityRecord(
        entityType: 'session_user',
        entityId: defaultAdminUserId,
        version: 1,
        payload: {
          'id': defaultAdminUserId,
          'is_local_admin': true,
          'must_change_password': true,
          'companyRoles': [
            {
              'companyId': defaultAdminCompanyId,
              'roles': ['admin'],
            },
            {
              'companyId': companyA,
              'roles': ['admin'],
            },
            {
              'companyId': companyB,
              'roles': ['admin'],
            },
          ],
        },
      );
      database.upsertEntityRecord(
        entityType: 'session_user',
        entityId: 'local-review-admin',
        version: 1,
        payload: const {'id': 'local-review-admin'},
      );
      database.upsertEntityRecord(
        entityType: 'company',
        entityId: 'local-company',
        version: 1,
        payload: const {
          'id': 'local-company',
          'name_en': 'Existing local company',
        },
      );
      database.upsertEntityRecord(
        entityType: 'company',
        entityId: companyA,
        version: 1,
        payload: {
          'id': companyA,
          'code': 'COMPANY_A',
          'name_ar': 'اسم قديم A',
          'name_en': 'Old label A',
        },
      );
      database.upsertEntityRecord(
        entityType: 'company',
        entityId: companyB,
        version: 1,
        payload: {
          'id': companyB,
          'code': 'COMPANY_B',
          'name_ar': 'اسم قديم B',
          'name_en': 'Old label B',
        },
      );
      database.upsertEntityRecord(
        entityType: 'product',
        entityId: 'product:old-demo-item',
        version: 1,
        payload: {'id': 'product:old-demo-item', 'company_id': companyA},
      );
      database.upsertEntityRecord(
        entityType: 'admin_image',
        entityId: 'image:old-demo-item',
        version: 1,
        payload: {'company_id': companyB, 'url': 'assets/removed.jpg'},
      );
      database.upsertEntityRecord(
        entityType: 'product',
        entityId: 'product:customer-item',
        version: 1,
        payload: {'id': 'product:customer-item', 'company_id': 'company-c'},
      );
      database.upsertEntityRecord(
        entityType: 'order',
        entityId: 'order-1',
        version: 1,
        payload: {'id': 'order-1', 'company_id': companyA},
      );
      database.setSyncMetadata('local_workspace_import_v2', 'complete');
      database.setSyncMetadata(legacyImportKey, 'complete');
      database.writeJsonCache('catalog:company-b', {
        'items': [
          {'company_id': companyB},
        ],
      });
      database.enqueueSyncOperation(
        operationId: 'demo-product-operation',
        entityType: 'product',
        entityId: 'product:old-demo-item',
        operation: 'upsert',
        payload: {'company_id': companyB},
        requestHash: 'demo-product-hash',
      );

      await seedLocalReviewDatabase(database);

      final admin = database.entityRecord('session_user', defaultAdminUserId)!;
      final adminPayload = admin['payload_json'] as String;
      expect(adminPayload, contains('"must_change_password":true'));
      expect(
        database.entityRecord('session_user', 'local-review-admin'),
        isNotNull,
      );
      expect(database.entityRecord('company', 'local-company'), isNotNull);
      final companyAPayload =
          database.entityRecord('company', companyA)!['payload_json'] as String;
      final companyBPayload =
          database.entityRecord('company', companyB)!['payload_json'] as String;
      expect(companyAPayload, contains('Old label A'));
      expect(companyAPayload, contains('COMPANY_A'));
      expect(companyBPayload, contains('Old label B'));
      expect(companyBPayload, contains('COMPANY_B'));
      expect(
        database.entityRecord('product', 'product:old-demo-item'),
        isNotNull,
      );
      expect(
        database.entityRecord('admin_image', 'image:old-demo-item'),
        isNotNull,
      );
      expect(
        database.entityRecord('product', 'product:customer-item'),
        isNotNull,
      );
      expect(database.entityRecord('order', 'order-1'), isNotNull);
      expect(database.pendingSyncCount(), 1);
      expect(database.readJsonCache('catalog:company-b'), isNotNull);
      expect(database.syncMetadata('local_workspace_import_v2'), 'complete');
      expect(database.syncMetadata(legacyImportKey), 'complete');
      expect(database.syncMetadata('legacy_demo_catalogs_purged_v1'), isNull);
      expect(database.syncMetadata('local_review_empty_v3'), isNull);
    },
  );

  test(
    'seed is idempotent and creates only the local workspace structure',
    () async {
      final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      addTearDown(database.close);
      final store = LocalEntityStore(database);

      await seedLocalReviewDatabase(database);
      final seededCompany = store.get('company', defaultAdminCompanyId)!;
      expect(seededCompany['name_ar'], 'الشركة 1');
      expect(seededCompany['local_only'], isTrue);
      expect(seededCompany['currency'], 'YER');
      expect(seededCompany['functional_currency'], 'YER');
      expect(store.get('currency', 'YER')?['code'], 'YER');
      expect(
        store.get('warehouse', '$defaultAdminCompanyId:main')?['company_id'],
        defaultAdminCompanyId,
      );
      store.put(
        type: 'company',
        id: defaultAdminCompanyId,
        payload: const {
          'id': defaultAdminCompanyId,
          'name_ar': 'اسم أدخله المستخدم',
          'currency': 'YER',
          'functional_currency': 'YER',
          'local_only': true,
        },
      );
      await seedLocalReviewDatabase(database);

      final company = store.get('company', defaultAdminCompanyId)!;
      expect(store.list('company'), hasLength(1));
      expect(company['name_ar'], 'اسم أدخله المستخدم');
      expect(company['currency'], 'YER');
      expect(company['functional_currency'], 'YER');
      expect(company['local_only'], isTrue);
      expect(store.get('currency', 'YER')?['code'], 'YER');
      final warehouses = store.list('warehouse');
      expect(warehouses, hasLength(1));
      expect(warehouses.single['company_id'], defaultAdminCompanyId);
      expect(warehouses.single['code'], 'MAIN');
      // البذرة تُنشئ 3 منتجات بادئة (SEED-001..003) للشركة المحلية — سلوك متعمد.
      final products = store.list('product');
      expect(products.map((r) => r['sku']?.toString()).toSet(), const {
        'SEED-001',
        'SEED-002',
        'SEED-003',
      });
      expect(store.list('category'), isEmpty);
      expect(store.list('order'), isEmpty);
    },
  );

  test(
    'upgrades an existing local admin without deleting roles or permissions',
    () async {
      final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      addTearDown(database.close);
      database.upsertEntityRecord(
        entityType: 'session_user',
        entityId: defaultAdminUserId,
        version: 1,
        payload: {
          'id': defaultAdminUserId,
          'is_local_admin': true,
          'companyRoles': [
            {
              'companyId': defaultAdminCompanyId,
              'roles': ['admin'],
              'permissions': ['inventory:write', 'custom:permission'],
            },
            {
              'companyId': 'another-local-company',
              'roles': ['viewer'],
              'permissions': ['reports:read'],
            },
          ],
        },
      );

      await seedLocalReviewDatabase(database);
      await seedLocalReviewDatabase(database);

      final payload = LocalEntityStore(database)
          .get('session_user', defaultAdminUserId)!;
      final roles = (payload['companyRoles'] as List).cast<Map>();
      final defaultRole = roles.firstWhere(
        (role) => role['companyId'] == defaultAdminCompanyId,
      );
      expect(defaultRole['roles'], ['admin']);
      expect(
        (defaultRole['permissions'] as List).toSet(),
        containsAll([
          'inventory:write',
          'custom:permission',
          'catalog:read',
          'catalog:write',
          'orders:read',
          'orders:write',
          'screen:permissions',
          'accounting:read',
          'companies:manage',
        ]),
      );
      expect(roles, hasLength(2));
      expect(roles.last['permissions'], ['reports:read']);
    },
  );

  test(
    'seed never upgrades a cloud user that shares the reserved local id',
    () async {
      final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      addTearDown(database.close);
      const cloudUser = {
        'id': defaultAdminUserId,
        'is_local_admin': false,
        'companyRoles': [
          {
            'companyId': 'cloud-company',
            'roles': ['viewer'],
            'permissions': ['reports:read'],
          },
        ],
      };
      database.upsertEntityRecord(
        entityType: 'session_user',
        entityId: defaultAdminUserId,
        version: 1,
        payload: cloudUser,
      );

      await seedLocalReviewDatabase(database);

      expect(
        LocalEntityStore(database).get('session_user', defaultAdminUserId),
        cloudUser,
      );
    },
  );

  test('explicit local reset remains empty and does not recreate seeded company data', () async {
    final rawDatabase = sqlite3.openInMemory();
    final database = LocalDatabase.inMemoryForTest(rawDatabase);
    addTearDown(database.close);

    database.setSyncMetadata('device_id', 'device-test');
    await seedLocalReviewDatabase(database);
    expect(database.entityRecord('company', 'local-company'), isNull);
    expect(database.syncMetadata('local_review_empty_v3'), isNull);

    database.resetLocalBusinessData();
    expect(database.entityRecord('company', 'local-company'), isNull);

    await seedLocalReviewDatabase(database);
    expect(database.entityRecord('company', 'local-company'), isNull);
    expect(database.syncMetadata('device_id'), 'device-test');
  });
}

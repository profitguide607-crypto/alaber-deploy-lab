import 'dart:convert';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/local_offline/local_workspace_importer.dart';
import 'package:app/core/local_offline/local_offline_seed.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

Map<String, dynamic> workspaceDocument() => {
  'schema_version': 1,
  'companies': <Map<String, dynamic>>[
    {
      'id': 'company-a',
      'code': 'COMPANY_A',
      'name_ar': 'شركة A',
      'name_en': 'Company A',
    },
  ],
  'warehouses': [
    {
      'id': 'warehouse-a',
      'company_id': 'company-a',
      'code': 'MAIN',
      'name_ar': 'المستودع الرئيسي',
      'name_en': 'Main warehouse',
    },
  ],
  'currencies': <Map<String, dynamic>>[],
  'categories': [
    {
      'id': 'category-a',
      'company_id': 'company-a',
      'slug': 'care',
      'name_ar': 'العناية',
      'name_en': 'Care',
    },
  ],
  'brands': <Map<String, dynamic>>[],
  'products': [
    {
      'product_id': 'product:sample-item',
      'slug': 'sample-item',
      'company_id': 'company-a',
      'warehouse_id': 'warehouse-a',
      'category_id': 'category-a',
      'name_ar': 'منتج اختباري',
      'name_en': 'Sample item',
      'image_url': 'https://images.example.test/sample-item.png',
      'images': [
        {
          'id': 'image:sample-item',
          'url': 'https://images.example.test/sample-item.png',
        },
      ],
    },
  ],
};

void main() {
  test(
    'imports a supplied workspace without inventing price or stock',
    () async {
      final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      addTearDown(database.close);
      await seedLocalReviewDatabase(database);
      final store = LocalEntityStore(database);
      store.put(
        type: 'currency',
        id: 'YER',
        payload: const {
          'code': 'YER',
          'minor_unit': 2,
          'name_en': 'Custom local currency name',
        },
      );
      final importer = LocalWorkspaceImporter(database);
      await importer.importDocument(
        jsonEncode(workspaceDocument()),
        sourceId: 'workspace-a',
      );

      expect(store.get('currency', 'YER')?['minor_unit'], 2);
      expect(
        store.get('currency', 'YER')?['name_en'],
        'Custom local currency name',
      );
      final product = store.get('product', 'product:sample-item');
      expect(product, isNotNull);
      expect(product!['price_minor'], isNull);
      expect(product['price_confirmed'], isFalse);
      expect(product['availability_known'], isFalse);
      expect(product['inventory_quantity'], isNull);
      expect(database.syncMetadata('workspace_import:workspace-a'), 'complete');
      expect(store.get('company', 'company-a')?['local_only'], isTrue);
      expect(
        store.get(
          'admin_image',
          'company-a:product:sample-item:image:sample-item',
        ),
        isNotNull,
      );

      store.put(
        type: 'product',
        id: 'product:sample-item',
        payload: {...product, 'name_en': 'Edited locally'},
      );
      await importer.importDocument(
        jsonEncode(workspaceDocument()),
        sourceId: 'workspace-a',
      );
      expect(
        store.get('product', 'product:sample-item')?['name_en'],
        'Edited locally',
      );
    },
  );

  test('rejects an unsupported source schema before writing any row', () async {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(database.close);
    final importer = LocalWorkspaceImporter(database);

    await expectLater(
      importer.importDocument(
        jsonEncode({'schema_version': 99}),
        sourceId: 'invalid-schema',
      ),
      throwsFormatException,
    );
    expect(database.entityRecords('company'), isEmpty);
    expect(database.entityRecords('product'), isEmpty);
    expect(database.syncMetadata('workspace_import:invalid-schema'), isNull);
  });

  test('rejects broken product references before partial import', () async {
    final source = workspaceDocument();
    (source['products'] as List<Map<String, dynamic>>).first['company_id'] =
        'missing-company';
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(database.close);
    final importer = LocalWorkspaceImporter(database);

    await expectLater(
      importer.importDocument(jsonEncode(source), sourceId: 'broken-reference'),
      throwsFormatException,
    );
    expect(database.entityRecords('company'), isEmpty);
    expect(database.entityRecords('product'), isEmpty);
    expect(database.syncMetadata('workspace_import:broken-reference'), isNull);
  });

  test(
    'rejects pre-existing company and product IDs without overwriting rows',
    () async {
      final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      addTearDown(database.close);
      final store = LocalEntityStore(database);
      store.put(
        type: 'company',
        id: 'company-a',
        payload: {'name_en': 'Keep company'},
      );
      store.put(
        type: 'product',
        id: 'product:sample-item',
        payload: {'name_en': 'Keep product'},
      );
      final importer = LocalWorkspaceImporter(database);

      await expectLater(
        importer.importDocument(
          jsonEncode(workspaceDocument()),
          sourceId: 'collision',
        ),
        throwsFormatException,
      );
      expect(store.get('company', 'company-a')?['name_en'], 'Keep company');
      expect(
        store.get('product', 'product:sample-item')?['name_en'],
        'Keep product',
      );
      expect(database.entityRecords('warehouse'), isEmpty);
      expect(database.syncMetadata('workspace_import:collision'), isNull);
    },
  );

  test('rejects product category and warehouse references owned by another company', () async {
    for (final field in ['category_id', 'warehouse_id']) {
      final source = workspaceDocument();
      (source['companies'] as List<Map<String, dynamic>>).add({
        'id': 'company-b',
        'code': 'COMPANY_B',
        'name_ar': 'شركة B',
        'name_en': 'Company B',
      });
      final rows = field == 'category_id'
          ? source['categories'] as List<Map<String, dynamic>>
          : source['warehouses'] as List<Map<String, dynamic>>;
      rows.first['company_id'] = 'company-b';
      final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      addTearDown(database.close);
      final importer = LocalWorkspaceImporter(database);

      await expectLater(
        importer.importDocument(jsonEncode(source), sourceId: 'cross-$field'),
        throwsFormatException,
      );
      expect(database.entityRecords('company'), isEmpty);
      expect(database.entityRecords('product'), isEmpty);
      expect(database.syncMetadata('workspace_import:cross-$field'), isNull);
    }
  });
}

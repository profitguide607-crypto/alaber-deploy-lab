import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:app/features/catalog/catalog_archive_guard.dart';
import 'package:app/features/catalog/local_catalog_export.dart';
import 'package:app/features/catalog/local_catalog_import_plan.dart';
import 'package:app/features/catalog/engine/catalog_engine_models.dart';
import 'package:app/features/catalog/storefront_query.dart';
import 'package:flutter_test/flutter_test.dart';

// Pure file/validation/source checks only. No database, transactions, API,
// stock posting, invoices or customer data; not business/UI acceptance.
const header =
    'sku,slug,nameAr,categoryId,variantSku,variantName,priceMinor,itemKind';
const row = 'X,x,تعريف,,X,تعريف,1,stock';
List<int> zip(Map<String, List<int>> files) {
  final archive = Archive();
  for (final entry in files.entries) {
    archive.add(ArchiveFile(entry.key, entry.value.length, entry.value));
  }
  final bytes = ZipEncoder().encode(archive);
  // ZipEncoder normalizes backslashes; restore raw hostile filename bytes so
  // this test exercises the reader, rather than the encoder's sanitization.
  if (files.keys.any((name) => name.contains('\\'))) {
    for (var i = 0; i < bytes.length; i++) {
      if (bytes[i] == 47) bytes[i] = 92;
    }
  }
  return bytes;
}

CatalogEngineDraft definition({
  String? company = 'scope',
  String? warehouse,
  bool published = false,
  int stock = 0,
}) => CatalogEngineDraft(
  sku: 'X',
  nameAr: 'تعريف',
  companyId: company,
  warehouseId: warehouse,
  stockQty: stock,
  published: published,
);
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'unpublished zero-stock definition needs no warehouse, price or image',
    () {
      expect(
        validateEngineDraft(definition()).where((i) => i.blocking),
        isEmpty,
      );
    },
  );
  test('company ownership stays required', () {
    expect(
      validateEngineDraft(definition(company: null)).map((i) => i.code),
      contains('COMPANY_REQUIRED'),
    );
  });
  test('publication still requires a warehouse', () {
    expect(
      validateEngineDraft(definition(published: true)).map((i) => i.code),
      contains('WAREHOUSE_REQUIRED'),
    );
  });
  test('nonzero stock cannot precede warehouse linking', () {
    expect(
      validateEngineDraft(definition(stock: 1)).map((i) => i.code),
      contains('WAREHOUSE_REQUIRED'),
    );
  });
  test('drafts do not leak to storefront through missing status', () {
    expect(StorefrontQuery.published({'state': 'draft'}), isFalse);
    expect(StorefrontQuery.published({'published': false}), isFalse);
    expect(
      StorefrontQuery.published({'state': 'published', 'published': true}),
      isTrue,
    );
  });
  test('CSV preflight has no warehouse and never rescales price', () async {
    final plan = LocalCatalogImportPlan.open(
      'catalog.csv',
      utf8.encode('$header\n$row'),
    );
    final drafts = await plan.drafts('catalog.csv', 'scope', 'YER');
    expect(drafts.single.warehouseId, isNull);
    expect(drafts.single.salePrice, 1);
    expect(drafts.single.stockQty, 0);
    expect(drafts.single.published, isFalse);
  });
  test('reject mixed case duplicate symbols before writes', () async {
    final plan = LocalCatalogImportPlan.open(
      'c.csv',
      utf8.encode('$header\n$row\nx,x,تعريف,,x,تعريف,1,stock'),
    );
    await expectLater(
      plan.drafts('c.csv', 'scope', 'YER'),
      throwsFormatException,
    );
  });
  test('invalid currency is not silently guessed', () async {
    final plan = LocalCatalogImportPlan.open(
      'c.csv',
      utf8.encode('$header\n$row'),
    );
    await expectLater(plan.drafts('c.csv', 'scope', ''), throwsFormatException);
  });
  for (final path in [
    '../c.csv',
    '/c.csv',
    'a/../c.csv',
    'a\\c.csv',
    'a:c.csv',
  ]) {
    test('reject unsafe archive path $path', () {
      expect(
        () => CatalogArchiveGuard.read(zip({path: utf8.encode('x')})),
        throwsFormatException,
      );
    });
  }
  test('case-colliding archive names rejected before decoding', () {
    expect(
      () => CatalogArchiveGuard.read(
        zip({
          'a.csv': [1],
          'A.csv': [2],
        }),
      ),
      throwsFormatException,
    );
  });
  test('declared expansion limit rejected before output allocation', () {
    final bytes = Uint8List.fromList(
      zip({
        'a.csv': [1],
      }),
    );
    final archive = ZipDirectory()..read(InputMemoryStream(bytes));
    expect(CatalogArchiveGuard.read(bytes)['a.csv'], [1]);
    ByteData.sublistView(bytes).setUint32(
      archive.centralDirectoryOffset + 24,
      CatalogArchiveGuard.maxFileBytes + 1,
      Endian.little,
    );
    expect(() => CatalogArchiveGuard.read(bytes), throwsFormatException);
    expect(
      () => LocalCatalogImportPlan.open(
        'x.zip',
        List<int>.filled(LocalCatalogImportPlan.maxFileBytes + 1, 0),
      ),
      throwsFormatException,
    );
  });
  test(
    'local importer uses guarded atomic definitions rather than cloud commands',
    () {
      final source = File('lib/features/catalog/catalog_write_repository.dart')
          .readAsStringSync();
      expect(source, contains('Future<int> importDrafts'));
      expect(source, contains('repo.store.database.transaction'));
      expect(source, contains('isAllowed: allowed'));
      expect(source, contains("syncMetadata('local_session_user_id')"));
    },
  );
  test('maintenance refresh does not close/reopen live SQLite provider', () {
    final source = File(
      'lib/features/account/local_data_management_actions.dart',
    ).readAsStringSync();
    expect(source, isNot(contains('invalidate(localDatabaseProvider)')));
    expect(source, contains('_refreshAfterMaintenance'));
    expect(source, contains('beginMaintenance'));
    expect(source, contains('runMaintenanceWork'));
  });
  test('neutral defaults are not a business-data generator', () {
    final source = File('lib/core/local_offline/neutral_company_defaults.dart')
        .readAsStringSync();
    expect(source, contains(r"'$year-01-01'"));
    for (final type in [
      'product',
      'order',
      'purchase_receipt',
      'journal_entry',
    ]) {
      expect(source, isNot(contains("type: '$type'")));
    }
    expect(
      source,
      contains("'defaults_origin': 'neutral_company_defaults_v1'"),
    );
  });
  const packPath = String.fromEnvironment('R21_CATALOG_PACK');
  test(
    'external owner attachment preflight and export/import image roundtrip',
    () async {
      final bytes = await File(packPath).readAsBytes();
      final plan = LocalCatalogImportPlan.open('catalog.zip', bytes);
      var products = 0, images = 0;
      final watch = Stopwatch()..start();
      for (final sheet in plan.sheets) {
        // ignore: avoid_print
        print('FILE_PHASE preview start ${watch.elapsedMilliseconds}ms');
        final drafts = await plan.drafts(sheet, 'scope', 'YER');
        // ignore: avoid_print
        print(
          'FILE_PHASE preview done ${drafts.length} ${watch.elapsedMilliseconds}ms',
        );
        expect(drafts, isNotEmpty);
        for (final draft in drafts) {
          expect(draft.stockQty, 0);
          expect(draft.warehouseId, isNull);
          expect(draft.published, isFalse);
          expect(draft.images, hasLength(1));
          expect(validateEngineDraft(draft).where((i) => i.blocking), isEmpty);
        }
        final exported = await exportLocalCatalog(drafts);
        // ignore: avoid_print
        print('FILE_PHASE export done ${watch.elapsedMilliseconds}ms');
        final reopened = LocalCatalogImportPlan.open('catalog.zip', exported);
        final again = await reopened.drafts(
          reopened.sheets.single,
          'scope',
          'YER',
        );
        expect(again.length, drafts.length);
        for (var i = 0; i < drafts.length; i++) {
          expect(again[i].sku, drafts[i].sku);
          expect(again[i].salePrice, drafts[i].salePrice);
          expect(
            again[i].images.single.reference,
            drafts[i].images.single.reference,
          );
          expect(
            again[i].attributes['barcode'],
            drafts[i].attributes['barcode'],
          );
        }
        products += drafts.length;
        images += drafts.where((d) => d.images.isNotEmpty).length;
      }
      // Counts only. External trial names and images are never committed.
      // ignore: avoid_print
      print(
        'EXTERNAL_FILE_PREFLIGHT products=$products images=$images; DB writes=0',
      );
    },
    skip: packPath.isEmpty ? 'External attachment not supplied' : false,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}

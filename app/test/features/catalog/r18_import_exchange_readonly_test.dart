import 'dart:async';

import 'package:app/features/catalog/catalog_batch_import.dart';
import 'package:app/features/catalog/catalog_import_export.dart';
import 'package:flutter_test/flutter_test.dart';

// Inert file values and callbacks only. No DB, finance or product API.
void main() {
  Map<String, dynamic> product() => {
    'sku': 'value-only-product',
    'slug': 'value-only-product',
    'nameAr': 'اسم للعرض فقط',
    'nameEn': 'Values only',
    'categoryId': 'value-only-category',
    'variants': [
      {'sku': 'value-only-v1', 'name': 'First', 'priceMinor': 0},
      {'sku': 'value-only-v2', 'name': 'Second', 'priceMinor': 17},
    ],
  };
  test('CSV roundtrip preserves every variant and exact minor amounts', () {
    final decoded = CatalogCsvCodec.decode(CatalogCsvCodec.encode([product()]));
    expect(decoded, [product()]);
    expect(
      CatalogBatchImport.prepare(decoded).single['variants'],
      hasLength(2),
    );
  });
  test('XLSX roundtrip preserves every variant as literal cells', () async {
    final bytes = await CatalogSpreadsheetCodec.encodeExcel([product()]);
    expect(await CatalogSpreadsheetCodec.decodeExcel(bytes), [product()]);
  });
  test('multiple products remain separate without discarding variants', () {
    final products = [
      product(),
      {
        ...product(),
        'sku': 'second',
        'slug': 'second',
        'variants': [
          {'sku': 'value-only-v3', 'name': 'Third', 'priceMinor': 1},
        ],
      },
    ];
    expect(CatalogCsvCodec.decode(CatalogCsvCodec.encode(products)), products);
  });
  for (final field in ['nameAr', 'slug', 'categoryId', 'imageUrl']) {
    test('conflicting $field cannot be silently merged for one SKU', () {
      final a = product();
      final b = {
        ...a,
        field: 'changed',
        'variants': [
          {'sku': 'value-only-v3', 'name': 'Third', 'priceMinor': 1},
        ],
      };
      expect(
        () => CatalogCsvCodec.decode(CatalogCsvCodec.encode([a, b])),
        throwsFormatException,
      );
    });
  }
  test('duplicate variant row is rejected rather than overwritten', () {
    expect(
      () => CatalogCsvCodec.decode(
        CatalogCsvCodec.encode([product(), product()]),
      ),
      throwsFormatException,
    );
  });
  for (final variants in [
    null,
    <dynamic>[],
    'corrupt',
    [3],
  ]) {
    test('malformed or absent export variants $variants fails explicitly', () {
      expect(
        () => CatalogCsvCodec.encode([
          {...product(), 'variants': variants},
        ]),
        throwsFormatException,
      );
    });
  }
  test('CSV quoted newlines commas and quotes remain exact', () {
    final row = {...product(), 'nameAr': 'اسم، "نص"\nثانٍ'};
    expect(CatalogCsvCodec.decode(CatalogCsvCodec.encode([row])), [row]);
  });
  test('duplicate server identity stops the remaining plan', () async {
    final batch = CatalogBatchImport();
    final b = {
      ...product(),
      'sku': 'second',
      'slug': 'second',
      'variants': [
        {'sku': 'other-v', 'name': 'Third', 'priceMinor': 1},
      ],
    };
    var calls = 0;
    await expectLater(
      batch.run(
        company: 'A',
        rows: [product(), b],
        isCurrent: () => true,
        create: (_) async {
          calls++;
          return {'id': 'same-ack'};
        },
        image: (_, _, _) async => {},
      ),
      throwsStateError,
    );
    expect(calls, 2);
    expect(batch.completed, 1);
    expect(batch.reviewRequired, true);
  });
  test('concurrent second start cannot send a second command', () async {
    final batch = CatalogBatchImport();
    final reply = Completer<Map<String, dynamic>>();
    var calls = 0;
    Future<Map<String, dynamic>> create(Map<String, dynamic> _) {
      calls++;
      return reply.future;
    }

    final run = batch.run(
      company: 'A',
      rows: [product()],
      isCurrent: () => true,
      create: create,
      image: (_, _, _) async => {},
    );
    await expectLater(
      batch.run(
        company: 'A',
        rows: [product()],
        isCurrent: () => true,
        create: create,
        image: (_, _, _) async => {},
      ),
      throwsStateError,
    );
    reply.complete({'id': 'only-ack'});
    await run;
    expect(calls, 1);
  });
  test(
    'network loss stops with no subsequent row or automatic resend',
    () async {
      final batch = CatalogBatchImport();
      var calls = 0;
      await expectLater(
        batch.run(
          company: 'A',
          rows: [product()],
          isCurrent: () => true,
          create: (_) async {
            calls++;
            throw TimeoutException('inert response loss');
          },
          image: (_, _, _) async => {},
        ),
        throwsA(isA<TimeoutException>()),
      );
      expect(calls, 1);
      expect(batch.reviewRequired, true);
      expect(batch.createdIds, isEmpty);
    },
  );
  for (final field in ['company_id', 'companyId', '_company']) {
    test(
      'cross-company $field acknowledgement cannot advance the batch',
      () async {
        final batch = CatalogBatchImport();
        await expectLater(
          batch.run(
            company: 'A',
            rows: [product()],
            isCurrent: () => true,
            create: (_) async => {'id': 'wrong-owner', field: 'B'},
            image: (_, _, _) async => {},
          ),
          throwsStateError,
        );
        expect(batch.completed, 0);
        expect(batch.reviewRequired, true);
      },
    );
  }
  test(
    'image reply URL mismatch retains product but no completed row',
    () async {
      final batch = CatalogBatchImport();
      await expectLater(
        batch.run(
          company: 'A',
          rows: [
            {...product(), 'imageUrl': 'https://example.invalid/a.png'},
          ],
          isCurrent: () => true,
          create: (_) async => {'id': 'product-ack'},
          image: (_, _, _) async => {
            'id': 'image-ack',
            'url': 'https://example.invalid/b.png',
          },
        ),
        throwsStateError,
      );
      expect(batch.createdIds, ['product-ack']);
      expect(batch.completed, 0);
    },
  );
}

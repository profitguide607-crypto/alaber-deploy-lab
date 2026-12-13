import 'dart:async';
import 'dart:convert';

import 'package:app/features/catalog/catalog_batch_import.dart';
import 'package:app/features/catalog/catalog_local_identity_guard.dart';
import 'package:app/features/catalog/catalog_import_export.dart';
import 'package:flutter_test/flutter_test.dart';

// Inert callback/value tests only; never a financial/product API or database.
void main() {
  Map<String, dynamic> draft([String suffix = '1']) => {
    'sku': 'sku-$suffix',
    'slug': 'product-$suffix',
    'nameAr': 'اسم للعرض',
    'categoryId': 'category-display',
    'variants': [
      {'sku': 'variant-$suffix', 'name': 'display', 'priceMinor': 1},
    ],
  };
  Map<String, dynamic> stored([String id = 'other']) => {
    'id': id,
    'company_id': 'A',
    'sku': 'taken-sku',
    'slug': 'taken-slug',
    'variants': [
      {'sku': 'taken-variant'},
    ],
  };
  void check(
    List<Map<String, dynamic>> rows, {
    String? target,
    String? sku = 'new-sku',
    String? slug = 'new-slug',
    List<String> variants = const [],
  }) => CatalogLocalIdentityGuard.verify(
    company: 'A',
    target: target,
    sku: sku,
    slug: slug,
    variantSkus: variants,
    rows: rows,
  );
  test('noncolliding identity is unchanged', () => check([stored()]));
  test(
    'product SKU collision fails before persistence',
    () => expect(() => check([stored()], sku: 'taken-sku'), throwsStateError),
  );
  test(
    'slug collision fails before persistence',
    () => expect(() => check([stored()], slug: 'taken-slug'), throwsStateError),
  );
  test(
    'create variant collision fails before persistence',
    () => expect(
      () => check([stored()], variants: ['taken-variant']),
      throwsStateError,
    ),
  );
  test(
    'explicitly foreign company is isolated',
    () => check([
      {...stored(), 'company_id': 'B'},
    ], sku: 'taken-sku'),
  );
  test(
    'foreign company at target global ID cannot be overwritten',
    () => expect(
      () => check([
        stored('self'),
        {...stored('self'), 'company_id': 'B'},
      ], target: 'self'),
      throwsStateError,
    ),
  );
  test(
    'unscoped collision cannot be silently adopted',
    () => expect(
      () => check([
        {...stored(), 'company_id': null},
      ], sku: 'taken-sku'),
      throwsStateError,
    ),
  );
  test(
    'contradictory aliases require review',
    () => expect(
      () => check([
        {...stored(), 'companyId': 'B'},
      ], sku: 'taken-sku'),
      throwsStateError,
    ),
  );
  test(
    'same product dual projections allowed only for identity-equivalent rows',
    () => check(
      [stored('self'), stored('self')],
      target: 'self',
      sku: 'taken-sku',
      slug: 'taken-slug',
    ),
  );
  test(
    'divergent same-product cache cannot be overwritten',
    () => expect(
      () => check([
        stored('self'),
        {...stored('self'), 'sku': 'different'},
      ], target: 'self'),
      throwsStateError,
    ),
  );
  test(
    'malformed variant cache fails closed',
    () => expect(
      () => check([
        {...stored(), 'variants': 'bad'},
      ]),
      throwsStateError,
    ),
  );
  for (final field in ['sku', 'slug']) {
    test(
      'batch duplicate $field caught in whole-file preflight',
      () => expect(
        () => CatalogBatchImport.prepare([
          draft(),
          {...draft('2'), field: draft()[field]},
        ]),
        throwsFormatException,
      ),
    );
  }
  test(
    'batch duplicate variant caught before first callback',
    () => expect(
      () => CatalogBatchImport.prepare([
        draft(),
        {...draft('2'), 'variants': draft()['variants']},
      ]),
      throwsFormatException,
    ),
  );
  test(
    'empty batch cannot claim success',
    () => expect(() => CatalogBatchImport.prepare([]), throwsFormatException),
  );
  for (final url in [
    'javascript:alert(1)',
    'http://host.invalid/x',
    'https://u:p@host.invalid/x',
    'https://host.invalid/x?token=secret',
    'https://host.invalid/x#fragment',
  ]) {
    test(
      'unsafe import image URL is preflight-only $url',
      () => expect(
        () => CatalogBatchImport.prepare([
          {...draft(), 'imageUrl': url},
        ]),
        throwsFormatException,
      ),
    );
  }
  test('invalid tail row prevents any inert create callback', () async {
    final batch = CatalogBatchImport();
    var calls = 0;
    await expectLater(
      batch.run(
        company: 'A',
        rows: [
          draft(),
          {...draft('2'), 'sku': ''},
        ],
        isCurrent: () => true,
        create: (body) async {
          calls++;
          return {'id': 'display-id'};
        },
        image: (_, _, _) async => {},
      ),
      throwsFormatException,
    );
    expect(calls, 0);
    expect(batch.reviewRequired, false);
  });
  test('ordered exact callbacks retain a confirmed prefix', () async {
    final batch = CatalogBatchImport();
    var calls = 0;
    await batch.run(
      company: 'A',
      rows: [draft(), draft('2')],
      isCurrent: () => true,
      create: (body) async => {'id': 'display-${++calls}'},
      image: (_, _, _) async => {},
    );
    expect(batch.completed, 2);
    expect(batch.createdIds, ['display-1', 'display-2']);
    expect(() => batch.createdIds.clear(), throwsUnsupportedError);
  });
  for (final flag in ['pending', 'local_pending', 'requires_online_commit']) {
    test('unconfirmed $flag stops batch and prohibits retry', () async {
      final batch = CatalogBatchImport();
      var calls = 0;
      Future<Map<String, dynamic>> create(Map<String, dynamic> body) async {
        calls++;
        return {'id': 'display-$calls', if (calls == 2) flag: true};
      }

      await expectLater(
        batch.run(
          company: 'A',
          rows: [draft(), draft('2'), draft('3')],
          isCurrent: () => true,
          create: create,
          image: (_, _, _) async => {},
        ),
        throwsStateError,
      );
      expect(batch.completed, 1);
      expect(calls, 2);
      expect(batch.reviewRequired, true);
      await expectLater(
        batch.run(
          company: 'A',
          rows: [draft('3')],
          isCurrent: () => true,
          create: create,
          image: (_, _, _) async => {},
        ),
        throwsStateError,
      );
      expect(calls, 2);
    });
  }
  test(
    'lost image acknowledgement retains created product but no completed row',
    () async {
      final batch = CatalogBatchImport();
      var creates = 0, images = 0;
      await expectLater(
        batch.run(
          company: 'A',
          rows: [
            {...draft(), 'imageUrl': 'https://example.invalid/image.png'},
            draft('2'),
          ],
          isCurrent: () => true,
          create: (body) async {
            creates++;
            return {'id': 'display-created'};
          },
          image: (_, _, _) async {
            images++;
            throw TimeoutException('inert');
          },
        ),
        throwsA(isA<TimeoutException>()),
      );
      expect(creates, 1);
      expect(images, 1);
      expect(batch.createdIds, ['display-created']);
      expect(batch.completed, 0);
      expect(batch.stage, 'image');
      expect(batch.reviewRequired, true);
    },
  );
  test('late context cannot advance or publish next row', () async {
    final batch = CatalogBatchImport();
    var current = true, calls = 0;
    await expectLater(
      batch.run(
        company: 'A',
        rows: [draft(), draft('2')],
        isCurrent: () => current,
        create: (body) async {
          calls++;
          current = false;
          return {'id': 'display-created'};
        },
        image: (_, _, _) async => {},
      ),
      throwsStateError,
    );
    expect(calls, 1);
    expect(batch.completed, 0);
    expect(batch.reviewRequired, true);
  });
  test(
    'duplicate header cannot overwrite a prior column',
    () => expect(
      () => CatalogCsvCodec.decode(
        'sku,sku,slug,nameAr,categoryId,variantSku,variantName,priceMinor\na,b,c,اسم,d,e,f,1',
      ),
      throwsFormatException,
    ),
  );
  test(
    'unclosed CSV quotation is rejected',
    () => expect(
      () => CatalogCsvCodec.decode(
        'sku,slug,nameAr,categoryId,variantSku,variantName,priceMinor\n"unclosed',
      ),
      throwsFormatException,
    ),
  );
  test('caller late edits do not change the frozen batch plan', () async {
    final first = Completer<Map<String, dynamic>>();
    final rows = [draft(), draft('2')];
    final sent = <String>[];
    final batch = CatalogBatchImport();
    final run = batch.run(
      company: 'A',
      rows: rows,
      isCurrent: () => true,
      create: (body) {
        sent.add(body['sku']);
        return sent.length == 1
            ? first.future
            : Future.value({'id': 'display-2'});
      },
      image: (_, _, _) async => {},
    );
    rows[1]['sku'] = 'late-change';
    first.complete({'id': 'display-1'});
    await run;
    expect(sent, ['sku-1', 'sku-2']);
    expect(jsonEncode(rows), contains('late-change'));
  });
}

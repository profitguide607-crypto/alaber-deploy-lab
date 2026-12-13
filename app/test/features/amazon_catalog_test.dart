import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/catalog/amazon/catalog_models.dart';

void main() {
  AlbumImageItem img(String id, {int pos = 0, bool cover = false, String alt = 'صورة'}) =>
      AlbumImageItem(id: id, storageKey: 'k/$id.jpg', position: pos, isPrimary: cover, altText: alt);

  group('AlbumRules', () {
    test('first image becomes the cover automatically', () {
      final List<AlbumImageItem> album = AlbumRules.add(<AlbumImageItem>[], img('a'));
      expect(album.length, 1);
      expect(album.first.isPrimary, isTrue);
      expect(album.first.position, 0);
    });

    test('a later image never steals the cover', () {
      List<AlbumImageItem> album = AlbumRules.add(<AlbumImageItem>[], img('a'));
      album = AlbumRules.add(album, img('b'));
      expect(album.where((AlbumImageItem i) => i.isPrimary).length, 1);
      expect(album.firstWhere((AlbumImageItem i) => i.isPrimary).id, 'a');
      expect(album[1].position, 1);
    });

    test('promotion keeps exactly one cover', () {
      List<AlbumImageItem> album = AlbumRules.add(<AlbumImageItem>[], img('a'));
      album = AlbumRules.add(album, img('b'));
      album = AlbumRules.promoteCover(album, 'b');
      final List<AlbumImageItem> covers =
          album.where((AlbumImageItem i) => i.isPrimary).toList();
      expect(covers.length, 1);
      expect(covers.single.id, 'b');
    });

    test('album is capped at ten images', () {
      List<AlbumImageItem> album = const <AlbumImageItem>[];
      for (int i = 0; i < 15; i++) {
        album = AlbumRules.add(album, img('i$i'));
      }
      expect(album.length, AlbumRules.maxImages);
      expect(album.map((AlbumImageItem i) => i.position).toList(),
          List<int>.generate(AlbumRules.maxImages, (int i) => i));
    });

    test('deleting the cover promotes the next image and closes the gap', () {
      List<AlbumImageItem> album = AlbumRules.add(<AlbumImageItem>[], img('a'));
      album = AlbumRules.add(album, img('b'));
      album = AlbumRules.add(album, img('c'));
      album = AlbumRules.remove(album, 'a');
      expect(album.map((AlbumImageItem i) => i.id).toList(), <String>['b', 'c']);
      expect(album.map((AlbumImageItem i) => i.position).toList(), <int>[0, 1]);
      expect(album.first.isPrimary, isTrue);
    });

    test('reorder survives and keeps contiguous positions', () {
      List<AlbumImageItem> album = AlbumRules.add(<AlbumImageItem>[], img('a'));
      album = AlbumRules.add(album, img('b'));
      album = AlbumRules.add(album, img('c'));
      album = AlbumRules.reorder(album, 2, 0);
      expect(album.map((AlbumImageItem i) => i.id).toList(), <String>['c', 'a', 'b']);
      expect(album.first.isPrimary, isFalse);
      expect(AlbumRules.cover(album)!.id, 'a');
      expect(album.map((AlbumImageItem i) => i.position).toList(), <int>[0, 1, 2]);
    });

    test('cover() falls back to the first image', () {
      expect(AlbumRules.cover(<AlbumImageItem>[img('a'), img('b', pos: 1)])!.id, 'a');
      expect(AlbumRules.cover(const <AlbumImageItem>[]), isNull);
    });
  });

  group('ProductTypeDef', () {
    const ProductTypeDef root = ProductTypeDef(
      id: 't-elec',
      name: 'إلكترونيات',
      slug: 'electronics',
      attributes: <AttributeDef>[
        AttributeDef(code: 'brand', label: 'الماركة', required: true),
        AttributeDef(code: 'warranty', label: 'الضمان', filterable: false),
      ],
    );
    const ProductTypeDef child =
        ProductTypeDef(id: 't-phone', name: 'جوالات', parentId: 't-elec');

    test('roots and children split correctly', () {
      final List<ProductTypeDef> all = <ProductTypeDef>[root, child];
      expect(ProductTypeDef.roots(all).map((ProductTypeDef t) => t.id), <String>['t-elec']);
      expect(ProductTypeDef.childrenOf(all, 't-elec').single.id, 't-phone');
      expect(child.isRoot, isFalse);
    });

    test('required and filterable partitions', () {
      expect(root.requiredAttributes.single.code, 'brand');
      expect(root.filterableAttributes.single.code, 'brand');
    });

    test('search matches name and slug case-insensitively', () {
      expect(root.matches('سيارات'), isFalse);
      expect(root.matches('إلكترون'), isTrue);
      expect(root.matches('ELECTRO'), isTrue);
      expect(root.matches(''), isTrue);
    });
  });

  group('CatalogRules', () {
    const ProductTypeDef type = ProductTypeDef(
      id: 't1',
      name: 'أثاث',
      attributes: <AttributeDef>[AttributeDef(code: 'material', label: 'الخامة', required: true)],
    );

    CatalogDraft good() => CatalogDraft(
          title: 'كرسي مكتبي',
          typeId: 't1',
          sku: 'SKU-1',
          priceMinor: 25000,
          description: 'كرسي مريح بظهر شبكي',
          images: <AlbumImageItem>[img('a')],
          attributes: <String, String>{'material': 'خشب'},
        );

    test('a complete draft can publish', () {
      expect(CatalogRules.canPublish(good(), type: type), isTrue);
      // 25 title + 15 type + 15 price + 20 first image + 10 attributes
      // + 5 description + 5 sku = 95; the last 5 need a 3-photo album.
      expect(CatalogRules.completeness(good(), type: type), 95);
      final CatalogDraft rich = good().copyWith(images: <AlbumImageItem>[
        img('a'), AlbumImageItem(id: 'b', storageKey: 'k/b', position: 1),
        AlbumImageItem(id: 'c', storageKey: 'k/c', position: 2),
      ]);
      expect(CatalogRules.completeness(rich, type: type), 100);
    });

    test('empty draft is blocked on every required field', () {
      final List<String> codes =
          CatalogRules.validate(CatalogDraft()).map((ValidationIssue i) => i.code).toList();
      expect(codes, containsAll(<String>[
        'TITLE_REQUIRED',
        'PRICE_INVALID',
        'IMAGES_REQUIRED',
      ]));
      expect(CatalogRules.canPublish(CatalogDraft()), isFalse);
    });

    test('title length bounds are enforced', () {
      final List<String> short =
          CatalogRules.validate(good().copyWith(title: 'ab')).map((ValidationIssue i) => i.code).toList();
      expect(short, contains('TITLE_TOO_SHORT'));
      final List<String> long =
          CatalogRules.validate(good().copyWith(title: 'x' * 121)).map((ValidationIssue i) => i.code).toList();
      expect(long, contains('TITLE_TOO_LONG'));
    });

    test('negative stock and zero weight are rejected', () {
      final List<String> codes = CatalogRules.validate(good().copyWith(stockQty: -1))
          .map((ValidationIssue i) => i.code)
          .toList();
      expect(codes, contains('STOCK_INVALID'));
      final List<String> weightCodes = CatalogRules.validate(
        CatalogDraft(
          title: 'كرسي',
          typeId: 't1',
          priceMinor: 100,
          weightG: 0,
          images: <AlbumImageItem>[img('a')],
        ),
      ).map((ValidationIssue i) => i.code).toList();
      expect(weightCodes, contains('WEIGHT_INVALID'));
    });

    test('publishing demands type required attributes, editing does not', () {
      final CatalogDraft missing = good().copyWith(attributes: const <String, String>{});
      expect(
        CatalogRules.validate(missing, type: type).map((ValidationIssue i) => i.code),
        isNot(contains('ATTRIBUTE_REQUIRED')),
      );
      expect(
        CatalogRules.validate(missing.copyWith(published: true), type: type)
            .map((ValidationIssue i) => i.code),
        contains('ATTRIBUTE_REQUIRED'),
      );
    });

    test('missing alt text and short description are warnings, not blockers', () {
      final List<ValidationIssue> issues = CatalogRules.validate(
        good().copyWith(images: <AlbumImageItem>[img('a', alt: '')], published: true, description: 'قصير'),
        type: type,
      );
      final List<String> warnings = issues
          .where((ValidationIssue i) => !i.blocking)
          .map((ValidationIssue i) => i.code)
          .toList();
      expect(warnings, containsAll(<String>['ALT_TEXT_MISSING', 'DESCRIPTION_SHORT']));
      expect(CatalogRules.canPublish(
        good().copyWith(images: <AlbumImageItem>[img('a', alt: '')]), type: type), isTrue);
    });
  });

  group('OfferMath', () {
    test('percentage offer discounts in basis points', () {
      const List<OfferRule> offers = <OfferRule>[
        OfferRule(kind: OfferKind.percentage, valueBp: 1500),
      ];
      expect(OfferMath.bestUnitPrice(10000, offers), 8500);
      expect(OfferMath.discountLabel(10000, 8500), 'وفّر 15%');
    });

    test('fixed offer never goes below zero', () {
      const List<OfferRule> offers = <OfferRule>[OfferRule(kind: OfferKind.fixed, amountMinor: 99999)];
      expect(OfferMath.bestUnitPrice(10000, offers), 0);
    });

    test('inactive offers and min quantity are respected', () {
      const List<OfferRule> offers = <OfferRule>[
        OfferRule(kind: OfferKind.percentage, valueBp: 5000, active: false),
        OfferRule(kind: OfferKind.percentage, valueBp: 2000, minQuantity: 3),
      ];
      expect(OfferMath.bestUnitPrice(10000, offers, quantity: 1), 10000);
      expect(OfferMath.bestUnitPrice(10000, offers, quantity: 3), 8000);
    });

    test('cheapest of several offers wins', () {
      const List<OfferRule> offers = <OfferRule>[
        OfferRule(kind: OfferKind.percentage, valueBp: 1000),
        OfferRule(kind: OfferKind.fixed, amountMinor: 3000),
        OfferRule(kind: OfferKind.freeShipping),
      ];
      expect(OfferMath.bestUnitPrice(10000, offers), 7000);
    });
  });
}

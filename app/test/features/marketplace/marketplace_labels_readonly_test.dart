import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/marketplace/marketplace_labels.dart';

void main() {
  const ar = MarketplaceLabels(arabic: true);
  const en = MarketplaceLabels(arabic: false);
  test('Arabic labels explain offers without changing wire identifiers', () {
    expect(ar.listingModes.keys, en.listingModes.keys);
    expect(ar.listingModes.length, 7);
    expect(ar.listing('rfq'), 'طلب عرض سعر');
    expect(ar.listing('dropship'), 'شحن من المورد إلى العميل');
    expect(ar.fulfillmentModes['third_party'], 'شركة شحن أو توصيل خارجية');
    expect(
      ar.listingModes.values,
      everyElement(isNot(matches(RegExp(r'^[A-Za-z ]+$')))),
    );
  });
  test('English locale and safe unknown labels are retained', () {
    expect(en.listing('rfq'), 'Request a quotation');
    expect(en.listing(null), 'Unknown listing type');
    expect(ar.listing('unverified'), 'نوع عرض غير موثق');
    expect(ar.listingModes.containsKey('unverified'), isFalse);
  });
  test('UI options are immutable', () {
    expect(() => ar.listingModes['rfq'] = 'Changed', throwsUnsupportedError);
    expect(() => ar.fulfillmentModes.clear(), throwsUnsupportedError);
  });
  test('absent and unsupported expiry facts never imply lot tracking', () {
    for (final value in [null, '', 'unknown', 'unsupported', 'yes', true]) {
      expect(MarketplaceLabels.supportsLotTracking(value), isFalse);
    }
    for (final value in ['optional_lot_level', 'required_for_category']) {
      expect(MarketplaceLabels.supportsLotTracking(value), isTrue);
    }
  });
  test('intro distinguishes local workflow from optional marketplace', () {
    expect(ar.purpose, contains('اختيارية'));
    expect(ar.purpose, contains('لا يربط حسابها ولا يرحّل عمولة'));
    expect(en.purpose, contains('not required for local sales'));
  });
  test(
    'screen uses localized filters without unsupported capability claim',
    () {
      final source = File(
        'lib/features/marketplace/marketplace_explorer_screen.dart',
      ).readAsStringSync();
      expect(source, contains('labels.listingModes'));
      expect(source, contains('labels.fulfillmentModes'));
      expect(source, contains('MarketplaceLabels.supportsLotTracking'));
      expect(source, isNot(contains("item['expiry_capability'] != 'unknown'")));
      final labels = File('lib/features/marketplace/marketplace_labels.dart')
          .readAsStringSync();
      for (final forbidden in [
        'LocalEntityStore',
        'Dio(',
        'upsertEntityRecord',
        'saleEntry(',
      ]) {
        expect(labels, isNot(contains(forbidden)));
      }
    },
  );
}

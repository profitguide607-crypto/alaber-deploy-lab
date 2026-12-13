import 'package:app/features/catalog/catalog_models.dart';
import 'package:app/features/catalog/product_purchase_selection.dart';
import 'package:app/features/catalog/product_purchase_controls.dart';
import 'package:app/features/catalog/storefront_query.dart';
import 'package:app/features/catalog/store_browse_widgets.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Presentation-only fixtures. No database, invoices, orders or journal writes.
const units = [
  CurrencyUnit('USD', 2),
  CurrencyUnit('YER', 0),
  CurrencyUnit('JOD', 3),
];
Map<String, dynamic> product() => {
  'id': 'presentation-only',
  'in_stock': true,
  'availability_known': true,
  'price_minor': 12345,
  'currency': 'USD',
};
ProductPurchaseSelection selection({
  Map<String, dynamic>? row,
  Map<String, dynamic>? variant,
  List<CurrencyUnit> currencies = units,
}) => ProductPurchaseSelection(
  product: row ?? product(),
  variant: variant,
  units: currencies,
);

void main() {
  group('read-only product purchase presentation', () {
    test('USD price respects configured precision without conversion', () {
      expect(selection().formattedPrice, '123.45 USD');
      expect(selection().canAdd(1), isTrue);
    });
    test('JOD and YER respect their own precision', () {
      expect(
        selection(row: {...product(), 'currency': 'JOD'}).formattedPrice,
        '12.345 JOD',
      );
      expect(
        selection(row: {...product(), 'currency': 'YER'}).formattedPrice,
        '12,345 YER',
      );
    });
    test('selected variant is the sole source of price and currency', () {
      final s = selection(
        variant: {
          'id': 'variant-only',
          'currency': 'JOD',
          'price_minor': 3456,
          'in_stock': 1,
        },
      );
      expect(s.id, 'variant-only');
      expect(s.currency, 'JOD');
      expect(s.priceMinor, 3456);
      expect(s.formattedPrice, '3.456 JOD');
    });
    test('variant missing price never falls back to product price', () {
      expect(
        selection(variant: {'id': 'v', 'in_stock': true}).canAdd(1),
        isFalse,
      );
    });
    test('cached description cannot be purchased', () {
      expect(
        selection(row: {...product(), '_cached': true}).canAdd(1),
        isFalse,
      );
    });
    test('unknown stock and inactive products cannot be purchased', () {
      expect(
        selection(row: {...product(), 'availability_known': false}).canAdd(1),
        isFalse,
      );
      expect(
        selection(row: {...product(), 'in_stock': false}).canAdd(1),
        isFalse,
      );
      expect(
        selection(row: {...product(), 'status': 'inactive'}).canAdd(1),
        isFalse,
      );
    });
    test('missing or invalid precision never assumes another currency', () {
      expect(selection(currencies: []).formattedPrice, '—');
      expect(
        selection(currencies: [const CurrencyUnit('USD', 5)]).canAdd(1),
        isFalse,
      );
    });
    test('fractional, negative and unsafe integer prices are rejected', () {
      for (final price in [-1, 1.5, 9007199254740992]) {
        expect(
          selection(row: {...product(), 'price_minor': price}).canAdd(1),
          isFalse,
        );
      }
    });
    test('quantity observes available units and transport bound', () {
      final s = selection(row: {...product(), 'available': 2});
      expect(s.canAdd(2), isTrue);
      expect(s.canAdd(3), isFalse);
      expect(s.canAdd(0), isFalse);
      expect(s.canAdd(100001), isFalse);
    });
  });
  group('storefront query, no repository mutations', () {
    final rows = [
      {
        'id': 'a',
        'company_id': 'c',
        'warehouse_id': 'w',
        'name_ar': 'زيت عناية',
        'sku': 'A',
        'status': 'active',
        'price_minor': 200,
        'currency': 'USD',
        'in_stock': true,
      },
      {
        'id': 'b',
        'company_id': 'c',
        'warehouse_id': 'w',
        'name_ar': 'عناية زيت',
        'status': 'active',
        'price_minor': 100,
        'currency': 'USD',
        'in_stock': false,
      },
      {
        'id': 'hidden',
        'company_id': 'c',
        'local_only': true,
        'status': 'inactive',
        'price_minor': 1,
      },
      {
        'id': 'unknown',
        'company_id': 'c',
        'warehouse_id': 'w',
        'name_ar': 'زيت',
        'currency': 'USD',
      },
      {'id': 'other', 'company_id': 'other', 'price_minor': 1},
    ];
    test('inactive local-only products stay hidden', () {
      expect(
        StorefrontQuery.filter(rows).any((r) => r['id'] == 'hidden'),
        isFalse,
      );
    });
    test('each search word must match irrespective of word order', () {
      expect(
        StorefrontQuery.filter(
          rows,
          companyId: 'c',
          query: '  عناية  زيت ',
        ).length,
        2,
      );
    });
    test('company and warehouse scope remain exact', () {
      expect(
        StorefrontQuery.filter(rows, companyId: 'c', warehouseId: 'w').length,
        3,
      );
    });
    test('missing prices remain last even descending', () {
      final result = StorefrontQuery.filter(
        rows,
        companyId: 'c',
        warehouseId: 'w',
        sort: 'price_desc',
      );
      expect(result.map((r) => r['id']), ['a', 'b', 'unknown']);
    });
    test('in-stock filter excludes unavailable rows', () {
      expect(
        StorefrontQuery.filter(
          rows,
          companyId: 'c',
          inStockOnly: true,
        ).map((r) => r['id']),
        ['a'],
      );
    });
    test('name ordering is implemented and deterministic', () {
      final result = StorefrontQuery.filter(
        rows,
        companyId: 'c',
        warehouseId: 'w',
        sort: 'name',
      );
      expect(result.first['id'], 'unknown');
    });
  });
  group('responsive and accessible widgets; no cart writes', () {
    for (final width in [320.0, 390.0, 768.0, 1440.0]) {
      testWidgets('purchase controls fit width $width at enlarged text', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 1600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var q = 1;
        var clicks = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(1.5)),
              child: child!,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: ProductPurchaseControls(
                    selection: selection(),
                    quantity: q,
                    busy: false,
                    scopeReady: true,
                    onQuantity: (v) => q = v,
                    onAdd: () => clicks++,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.byIcon(Icons.add));
        expect(q, 2);
        await tester.tap(find.byType(FilledButton));
        expect(clicks, 1);
      });
    }
    test('grid uses container width and reserves space for text', () {
      expect(StoreGridLayout.columns(320), 1);
      expect(StoreGridLayout.columns(390), 2);
      expect(StoreGridLayout.columns(768), 3);
      expect(StoreGridLayout.columns(1440), 5);
      expect(
        StoreGridLayout.extent(390, 2),
        greaterThan(StoreGridLayout.extent(390, 1)),
      );
    });
  });
}

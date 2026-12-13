import 'dart:io';

import 'package:app/features/catalog/catalog_import_export.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('catalog spreadsheet imports a real legacy XLS workbook', () async {
    final bytes = await File('test/fixtures/catalog_legacy.xls').readAsBytes();
    final decoded = await CatalogSpreadsheetCodec.decodeExcel(bytes);
    expect(decoded.single['nameAr'], 'مصل قديم');
    final variant = (decoded.single['variants'] as List).single as Map;
    expect(variant['priceMinor'], 990);
    expect(variant['barcode'], '6280000000001');
  });

  test('catalog spreadsheet round-trips an XLSX workbook with Arabic and identifiers', () async {
    final source = <Map<String, dynamic>>[
      {
        'sku': 'P-1', 'slug': 'serum', 'nameAr': 'مصل فاخر', 'categoryId': 'cat-1',
        'image_url': 'https://images.example.test/product.png',
        'variants': [
          {
            'sku': 'P-1-30', 'name': '30 ml', 'priceMinor': 1250,
            'barcode': '6281234567890', 'qrCode': 'QR-1',
            'manufactureDate': '2026-10-01', 'expiryDate': '2028-10-01',
          },
        ],
      },
    ];
    final bytes = await CatalogSpreadsheetCodec.encodeExcel(source);
    final decoded = await CatalogSpreadsheetCodec.decodeExcel(bytes);
    expect(decoded.single['nameAr'], 'مصل فاخر');
    expect(decoded.single['imageUrl'], 'https://images.example.test/product.png');
    final variant = (decoded.single['variants'] as List).single as Map;
    expect(variant['priceMinor'], 1250);
    expect(variant['barcode'], '6281234567890');
    expect(variant['expiryDate'], '2028-10-01');
  });

  test('catalog CSV round-trips Arabic values, quotes, and optional identifiers', () {
    final csv = CatalogCsvCodec.encode([
      {
        'sku': 'P-1',
        'slug': 'serum',
        'name_ar': 'مصل، "فاخر"',
        'name_en': 'Premium serum',
        'description_ar': 'وصف طويل',
        'category_id': 'cat-1',
        'image_url': 'https://images.example.test/product.png',
        'variants': [
          {
            'sku': 'P-1-30',
            'name': '30 ml',
            'price_minor': 1250,
            'item_kind': 'stock',
            'barcode': '6281234567890',
            'qr_code': 'https://qr.example.test/1',
            'manufacture_date': '2026-10-01',
            'expiry_date': '2028-10-01',
          },
        ],
      },
    ]);
    final rows = CatalogCsvCodec.decode(csv);
    expect(rows.single['nameAr'], 'مصل، "فاخر"');
    expect(rows.single['imageUrl'], 'https://images.example.test/product.png');
    final variant = (rows.single['variants'] as List).single as Map;
    expect(variant['priceMinor'], 1250);
    expect(variant['barcode'], '6281234567890');
    expect(variant['expiryDate'], '2028-10-01');
  });

  test('catalog CSV rejects files without the required import contract', () {
    expect(() => CatalogCsvCodec.decode('sku,slug\nP-1,p-1\n'), throwsFormatException);
  });

  test('catalog CSV tolerates omitted optional columns', () {
    final rows = CatalogCsvCodec.decode(
      'sku,slug,nameAr,categoryId,variantSku,variantName,priceMinor\n'
      'P-2,serum-2,مصل,cat-1,P-2-A,العبوة,0\n',
    );
    expect(rows.single['nameAr'], 'مصل');
    expect(rows.single.containsKey('imageUrl'), isFalse);
    expect((rows.single['variants'] as List).single['priceMinor'], 0);
  });
}

import 'dart:convert';

import 'package:archive/archive.dart';

import 'catalog_import_export.dart';
import 'catalog_archive_guard.dart';
import 'engine/catalog_engine_models.dart';

/// Definition-only export. Balances, costs, transactions, identities and keys
/// belong to the encrypted workspace backup, not a catalog interchange file.
Future<List<int>> exportLocalCatalog(List<CatalogEngineDraft> products) async {
  if (products.isEmpty || products.length > 500) {
    throw const FormatException('اختر 1 إلى 500 صنف للتصدير');
  }
  final archive = Archive();
  final rows = <Map<String, dynamic>>[];
  var expanded = 0;
  final skus = <String>{};
  for (final product in products) {
    if (!RegExp(r'^[A-Za-z0-9._-]{1,80}$').hasMatch(product.sku) ||
        !skus.add(product.sku.toLowerCase())) {
      throw const FormatException('رمز صنف غير صالح أو مكرر');
    }
    final row = product.toJson()..remove('image_url');
    row['slug'] = product.sku.toLowerCase();
    row['variants'] = [
      {
        'sku': product.attributes['import_variant_sku'] ?? product.sku,
        'name': product.nameAr,
        'priceMinor': product.salePrice,
        'itemKind': 'stock',
        for (final key in [
          'barcode',
          'qrCode',
          'manufactureDate',
          'expiryDate',
        ])
          if (product.attributes[key] != null) key: product.attributes[key],
      },
    ];
    row['categoryId'] =
        product.categoryId ??
        product.attributes['import_category_reference'] ??
        '';
    row.remove('category_id');
    rows.add(row);
    if (product.images.isEmpty) continue;
    final image = product.images.first.reference;
    final prefix = image.startsWith('data:image/png;base64,')
        ? 'png'
        : image.startsWith('data:image/jpeg;base64,')
        ? 'jpg'
        : null;
    if (prefix == null) {
      throw const FormatException(
        'توجد صور غير محلية؛ استخدم النسخة الاحتياطية المكتملة',
      );
    }
    if (image.length > 2200000) {
      throw const FormatException('صورة أكبر من الحد');
    }
    final data = base64Decode(image.substring(image.indexOf(',') + 1));
    expanded += data.length;
    if (data.length > 1600000 ||
        expanded > CatalogArchiveGuard.maxExpandedBytes) {
      throw const FormatException('صور كثيرة في الدفعة');
    }
    archive.add(
      ArchiveFile('images/${product.sku}.$prefix', data.length, data),
    );
  }
  final excel = await CatalogSpreadsheetCodec.encodeExcel(rows);
  archive.add(ArchiveFile('catalog.xlsx', excel.length, excel));
  final bytes = ZipEncoder().encode(archive);
  // Apply the same guard used by the importer before offering a saved file.
  CatalogArchiveGuard.inspect(bytes);
  return bytes;
}

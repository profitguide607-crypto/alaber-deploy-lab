import 'dart:convert';
import 'dart:typed_data';

import 'catalog_image_content.dart';

import 'catalog_archive_guard.dart';

import 'catalog_import_export.dart';
import 'engine/catalog_engine_models.dart';

/// File-only preflight. No database, HTTP, quantities, or journal writes.
class LocalCatalogImportPlan {
  LocalCatalogImportPlan(this.files);
  final Map<String, List<int>> files;
  static const maxFileBytes = 16 * 1024 * 1024;
  static const maxExpandedBytes = 64 * 1024 * 1024;

  static LocalCatalogImportPlan open(String name, List<int> bytes) {
    if (bytes.isEmpty || bytes.length > maxFileBytes) {
      throw const FormatException('حجم الملف غير مسموح');
    }
    if (!name.toLowerCase().endsWith('.zip')) {
      return LocalCatalogImportPlan({name: List.unmodifiable(bytes)});
    }
    return LocalCatalogImportPlan(CatalogArchiveGuard.read(bytes));
  }

  List<String> get sheets => files.keys.where((path) {
    final name = path.toLowerCase();
    return name.endsWith('.csv') || name.endsWith('.xlsx');
  }).toList()..sort();

  Future<List<CatalogEngineDraft>> drafts(
    String sheet,
    String company,
    String currency,
  ) async {
    if (company.isEmpty || !RegExp(r'^[A-Z]{3}$').hasMatch(currency)) {
      throw const FormatException('اختر شركة ذات عملة معتمدة');
    }
    final bytes = files[sheet];
    if (bytes == null || !sheets.contains(sheet)) {
      throw const FormatException('اختر ملف أصناف من الحزمة');
    }
    if (sheet.toLowerCase().endsWith('.xlsx')) {
      CatalogArchiveGuard.inspect(bytes);
    }
    final rows = sheet.toLowerCase().endsWith('.csv')
        ? CatalogCsvCodec.decode(utf8.decode(bytes))
        : await CatalogSpreadsheetCodec.decodeExcel(bytes);
    if (rows.isEmpty || rows.length > 500) {
      throw const FormatException('يُسمح باستيراد 1 إلى 500 منتج في الدفعة');
    }
    final seen = <String>{};
    final result = <CatalogEngineDraft>[];
    for (final row in rows) {
      final sku = '${row['sku'] ?? ''}';
      final name = '${row['nameAr'] ?? ''}';
      if (!RegExp(r'^[A-Za-z0-9._-]{1,80}$').hasMatch(sku) ||
          !seen.add(sku.toLowerCase()) ||
          name.trim().isEmpty ||
          name.length > 160) {
        throw const FormatException('اسم أو رمز صنف غير صالح أو مكرر');
      }
      final variants = row['variants'];
      if (variants is! List ||
          variants.length != 1 ||
          variants.single is! Map) {
        throw const FormatException(
          'استيراد المتغيرات المتعددة يحتاج مراجعة؛ لم يُحفظ شيء',
        );
      }
      final variant = variants.single as Map;
      final kind = variant['itemKind'] ?? 'stock';
      if (!['stock', 'product'].contains(kind)) {
        throw const FormatException('هذا المسار للأصناف المخزنية فقط');
      }
      final price = variant['priceMinor'];
      if (price is! int || price < 0 || price > 9007199254740991) {
        throw const FormatException('سعر الصنف غير صالح');
      }
      final image = await _image(sku);
      result.add(
        CatalogEngineDraft(
          sku: sku,
          nameAr: name,
          nameEn: '${row['nameEn'] ?? ''}',
          description: '${row['descriptionAr'] ?? ''}',
          companyId: company,
          currency: currency,
          salePrice: price,
          published:
              false, // Explicit review/publication, never automatic sales.
          attributes: {
            if ('${row['categoryId'] ?? ''}'.isNotEmpty)
              'import_category_reference': '${row['categoryId']}',
            'import_variant_sku': '${variant['sku'] ?? ''}',
            for (final field in [
              'barcode',
              'qrCode',
              'manufactureDate',
              'expiryDate',
            ])
              if (variant[field] != null) field: '${variant[field]}',
            if (row['imageUrl'] != null)
              'import_image_url_not_fetched': '${row['imageUrl']}',
          },
          images: image == null
              ? const []
              : [
                  CatalogEngineImage(
                    id: 'cover',
                    reference: image,
                    altText: name,
                    isPrimary: true,
                  ),
                ],
        ),
      );
    }
    return List.unmodifiable(result);
  }

  Future<String?> _image(String sku) async {
    final matches = files.entries
        .where(
          (e) => [
            '${sku.toLowerCase()}.jpg',
            '${sku.toLowerCase()}.jpeg',
            '${sku.toLowerCase()}.png',
          ].contains(e.key.split('/').last.toLowerCase()),
        )
        .toList();
    if (matches.isEmpty) return null;
    if (matches.length != 1) {
      throw const FormatException('أكثر من صورة غلاف للصنف نفسه');
    }
    final b = matches.single.value;
    final png =
        b.length > 8 && b.take(8).join(',') == '137,80,78,71,13,10,26,10';
    final jpeg = b.length > 4 && b[0] == 255 && b[1] == 216 && b[2] == 255;
    if (b.length > 1600000 || (!png && !jpeg)) {
      throw const FormatException('صورة غير صالحة أو أكبر من الحد المسموح');
    }
    await verifyCatalogImageContent(
      Uint8List.fromList(b),
      png ? 'image/png' : 'image/jpeg',
    );
    return 'data:image/${png ? 'png' : 'jpeg'};base64,${base64Encode(b)}';
  }
}

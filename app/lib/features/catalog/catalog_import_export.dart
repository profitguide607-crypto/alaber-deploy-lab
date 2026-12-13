import 'dart:convert';
import 'dart:typed_data';

import 'package:excel_plus/excel_plus.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';
import 'catalog_admin_repository.dart';
import 'catalog_admin_strings.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/metadata_context.dart';
import 'catalog_batch_import.dart';
import 'package:app/core/widgets/status_snack.dart';
part 'catalog_import_export_panel.dart';

const _headers = <String>[
  'sku',
  'slug',
  'nameAr',
  'nameEn',
  'descriptionAr',
  'categoryId',
  'variantSku',
  'variantName',
  'priceMinor',
  'itemKind',
  'barcode',
  'qrCode',
  'manufactureDate',
  'expiryDate',
  'imageUrl',
];

class CatalogSpreadsheetCodec {
  const CatalogSpreadsheetCodec._();

  static Future<List<Map<String, dynamic>>> decodeExcel(List<int> bytes) async {
    final workbook = await Excel.decodeBytesAsync(bytes);
    if (workbook.tables.isEmpty) return const [];
    final sheet = workbook[workbook.tables.keys.first];
    final rows = sheet.rows
        .map((row) => row.map((cell) => _cellText(cell?.value)).toList())
        .toList(growable: false);
    return CatalogCsvCodec.decodeRows(rows);
  }

  static Future<List<int>> encodeExcel(
    Iterable<Map<String, dynamic>> products,
  ) async {
    final workbook = Excel.createExcel();
    final sheet = workbook[workbook.tables.keys.first];
    sheet.appendRow(_headers.map(TextCellValue.new).toList());
    for (final row in _exportRows(products)) {
      final values = _rowValues(row);
      sheet.appendRow([
        for (var index = 0; index < values.length; index++)
          index == 8
              ? IntCellValue(int.tryParse(values[index]) ?? 0)
              : TextCellValue(values[index]),
      ]);
    }
    return await workbook.encodeAsync() ??
        (throw StateError('Excel workbook encoding returned no bytes'));
  }

  // Catalog exchange preserves every variant; this is not an album/DB backup.
  static Iterable<Map<String, dynamic>> _exportRows(
    Iterable<Map<String, dynamic>> products,
  ) sync* {
    for (final product in products) {
      final variants = product['variants'];
      if (variants is! List || variants.isEmpty) {
        throw const FormatException('Catalog export requires variants');
      }
      for (final variant in variants) {
        if (variant is! Map) {
          throw const FormatException('Invalid catalog export variant');
        }
        yield {
          ...product,
          'variants': [variant],
        };
      }
    }
  }

  static String _cellText(CellValue? value) => switch (value) {
    null => '',
    TextCellValue(:final value) => value.toString(),
    IntCellValue(:final value) => value.toString(),
    DoubleCellValue(:final value) => value.toString(),
    BoolCellValue(:final value) => value.toString(),
    DateCellValue(:final year, :final month, :final day) => _date(
      year,
      month,
      day,
    ),
    DateTimeCellValue(:final year, :final month, :final day) => _date(
      year,
      month,
      day,
    ),
    FormulaCellValue(:final cachedValue, :final formula) =>
      cachedValue ?? formula,
    _ => value.toString(),
  };

  static String _date(int year, int month, int day) =>
      '$year-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';

  static List<String> _rowValues(Map<String, dynamic> row) {
    final variants = row['variants'] is List
        ? (row['variants'] as List).whereType<Map>().toList()
        : const <Map>[];
    final variant = variants.isEmpty ? row : variants.first;
    return [
      _text(row['sku']),
      _text(row['slug']),
      _text(row['name_ar'] ?? row['nameAr']),
      _text(row['name_en'] ?? row['nameEn']),
      _text(row['description_ar'] ?? row['descriptionAr']),
      _text(row['category_id'] ?? row['categoryId']),
      _text(variant['sku']),
      _text(variant['name']),
      _text(variant['price_minor'] ?? variant['priceMinor']),
      _text(variant['item_kind'] ?? variant['itemKind']),
      _text(variant['barcode']),
      _text(variant['qr_code'] ?? variant['qrCode']),
      _text(variant['manufacture_date'] ?? variant['manufactureDate']),
      _text(variant['expiry_date'] ?? variant['expiryDate']),
      _text(row['image_url'] ?? row['imageUrl']),
    ];
  }

  static String _text(Object? value) => value?.toString() ?? '';
}

class CatalogCsvCodec {
  const CatalogCsvCodec._();

  static String encode(Iterable<Map<String, dynamic>> rows) {
    final output = StringBuffer('\uFEFF');
    output.writeln(_headers.map(_cell).join(','));
    for (final row in CatalogSpreadsheetCodec._exportRows(rows)) {
      output.writeln(
        CatalogSpreadsheetCodec._rowValues(row).map(_cell).join(','),
      );
    }
    return output.toString();
  }

  static List<Map<String, dynamic>> decode(String source) =>
      decodeRows(_parse(source.replaceFirst('\uFEFF', '')));

  static List<Map<String, dynamic>> decodeRows(List<List<String>> rows) {
    if (rows.isEmpty) return const [];
    final header = rows.first.map((value) => value.trim()).toList();
    if (header.toSet().length != header.length ||
        header.any((v) => v.isEmpty)) {
      throw const FormatException('Ambiguous catalog import columns');
    }
    final indexes = {for (var i = 0; i < header.length; i++) header[i]: i};
    for (final required in [
      'sku',
      'slug',
      'nameAr',
      'categoryId',
      'variantSku',
      'variantName',
      'priceMinor',
    ]) {
      if (!indexes.containsKey(required)) {
        throw const FormatException('Missing catalog import column');
      }
    }
    String value(List<String> row, String key) {
      final index = indexes[key];
      return index != null && row.length > index ? row[index].trim() : '';
    }

    final decoded = <Map<String, dynamic>>[
      for (final row in rows.skip(1))
        if (row.any((cell) => cell.trim().isNotEmpty))
          {
            'sku': value(row, 'sku'),
            'slug': value(row, 'slug'),
            'nameAr': value(row, 'nameAr'),
            if (value(row, 'nameEn').isNotEmpty) 'nameEn': value(row, 'nameEn'),
            if (value(row, 'descriptionAr').isNotEmpty)
              'descriptionAr': value(row, 'descriptionAr'),
            'categoryId': value(row, 'categoryId'),
            'variants': [
              {
                'sku': value(row, 'variantSku'),
                'name': value(row, 'variantName'),
                'priceMinor':
                    int.tryParse(value(row, 'priceMinor')) ??
                    (throw const FormatException('Invalid priceMinor')),
                if (value(row, 'itemKind').isNotEmpty)
                  'itemKind': value(row, 'itemKind'),
                if (value(row, 'barcode').isNotEmpty)
                  'barcode': value(row, 'barcode'),
                if (value(row, 'qrCode').isNotEmpty)
                  'qrCode': value(row, 'qrCode'),
                if (value(row, 'manufactureDate').isNotEmpty)
                  'manufactureDate': value(row, 'manufactureDate'),
                if (value(row, 'expiryDate').isNotEmpty)
                  'expiryDate': value(row, 'expiryDate'),
              },
            ],
            if (indexes.containsKey('imageUrl') &&
                value(row, 'imageUrl').isNotEmpty)
              'imageUrl': value(row, 'imageUrl'),
          },
    ];
    final grouped = <String, Map<String, dynamic>>{};
    for (final row in decoded) {
      final sku = row['sku'] as String;
      final previous = grouped[sku];
      if (previous == null) {
        grouped[sku] = row;
        continue;
      }
      final metadata = {...row}..remove('variants');
      final priorMetadata = {...previous}..remove('variants');
      if (jsonEncode(metadata) != jsonEncode(priorMetadata)) {
        throw const FormatException('Conflicting catalog product rows');
      }
      final existing = previous['variants'] as List;
      final next = (row['variants'] as List).single;
      if (existing.any((v) => v['sku'] == next['sku'])) {
        throw const FormatException('Duplicate catalog variant row');
      }
      existing.add(next);
    }
    return grouped.values.toList(growable: false);
  }

  static String _cell(Object? value) {
    final text = value?.toString() ?? '';
    return '"${text.replaceAll('"', '""')}"';
  }

  static List<List<String>> _parse(String source) {
    final result = <List<String>>[];
    var row = <String>[];
    var cell = StringBuffer();
    var quoted = false;
    for (var i = 0; i < source.length; i++) {
      final char = source[i];
      if (char == '"') {
        if (quoted && i + 1 < source.length && source[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          quoted = !quoted;
        }
      } else if (char == ',' && !quoted) {
        row.add(cell.toString());
        cell = StringBuffer();
      } else if ((char == '\n' || char == '\r') && !quoted) {
        if (char == '\r' && i + 1 < source.length && source[i + 1] == '\n') i++;
        row.add(cell.toString());
        result.add(row);
        row = <String>[];
        cell = StringBuffer();
      } else {
        cell.write(char);
      }
    }
    if (quoted) throw const FormatException('Unclosed catalog CSV quote');
    if (cell.isNotEmpty || row.isNotEmpty) {
      row.add(cell.toString());
      result.add(row);
    }
    return result;
  }
}

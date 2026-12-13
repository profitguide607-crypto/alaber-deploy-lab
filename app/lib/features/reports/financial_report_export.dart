import 'dart:convert';

import 'package:excel_plus/excel_plus.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';

import 'financial_report_print.dart';

enum FinancialExportFormat { csv, json, xlsx, pdf }

/// All formats use the exact displayed snapshot and explicit scope metadata.
/// This encoder never fetches data or treats cached evidence as fresh evidence.
abstract final class FinancialReportExport {
  static Map<String, dynamic> snapshot(
    Map<String, dynamic> report,
    Map<String, dynamic> scope,
  ) {
    if (report['rows'] is! List ||
        report['totals'] is! Map ||
        (report['rows'] as List).any((row) => row is! Map) ||
        scope['companies'] is! List ||
        (scope['companies'] as List).isEmpty ||
        !RegExp(r'^[A-Z]{3}$').hasMatch('${scope['currency']}')) {
      throw StateError('report_export_snapshot_invalid');
    }
    void validate(Object? value, [String key = '']) {
      if (value is Map) {
        for (final entry in value.entries) {
          validate(entry.value, '${entry.key}');
        }
      } else if (value is List) {
        for (final item in value) {
          validate(item, key);
        }
      } else if ((key.endsWith('Minor') || key.endsWith('_minor')) &&
          value != null &&
          (value is! int || value.abs() > 9007199254740991)) {
        throw StateError('report_export_amount_invalid');
      }
    }

    validate(report);
    if (report['currency'] != null && report['currency'] != scope['currency']) {
      throw StateError('report_export_currency_mismatch');
    }
    return jsonDecode(
      jsonEncode({
        'schema': 'alaber_report_snapshot_v1',
        'scope': scope,
        'amount_basis': 'integer_minor_units_no_currency_conversion',
        'freshness': report['dataFreshness'] ?? 'unverified',
        'business_acceptance': false,
        'report': report,
      }),
    ) as Map<String, dynamic>;
  }

  static List<List<Object?>> table(Map<String, dynamic> snapshot) {
    final report = snapshot['report'] as Map;
    String scalar(Object? value) =>
        value is Map || value is List ? jsonEncode(value) : '${value ?? ''}';
    return [
      ['section', 'row', 'field', 'value'],
      for (final entry in snapshot.entries.where((e) => e.key != 'report'))
        ['metadata', '', entry.key, scalar(entry.value)],
      for (final entry in report.entries.where(
        (e) => e.key != 'rows' && e.key != 'totals',
      ))
        ['report_metadata', '', entry.key, scalar(entry.value)],
      for (var i = 0; i < (report['rows'] as List).length; i++)
        for (final entry in ((report['rows'] as List)[i] as Map).entries)
          [
            'row',
            i + 1,
            '${entry.key}',
            entry.value is num ? entry.value : scalar(entry.value),
          ],
      for (final entry in (report['totals'] as Map).entries)
        [
          'total',
          '',
          '${entry.key}',
          entry.value is num ? entry.value : scalar(entry.value),
        ],
    ];
  }

  static String csvCell(Object? value) {
    var text = '${value ?? ''}';
    // Numeric negatives remain numbers. User-controlled strings cannot be formulas.
    if (value is! num && RegExp(r'^[\s\x00-\x1f]*[=+\-@]').hasMatch(text)) {
      text = "'$text";
    }
    return '"${text.replaceAll('"', '""')}"';
  }

  static Future<Uint8List> encode(
    FinancialExportFormat format,
    Map<String, dynamic> snapshot,
  ) async {
    if (format == FinancialExportFormat.json) {
      return Uint8List.fromList(
        utf8.encode(const JsonEncoder.withIndent('  ').convert(snapshot)),
      );
    }
    final rows = table(snapshot);
    if (format == FinancialExportFormat.csv) {
      return Uint8List.fromList(
        utf8.encode(
          '\uFEFF${rows.map((row) => row.map(csvCell).join(',')).join('\r\n')}\r\n',
        ),
      );
    }
    if (format == FinancialExportFormat.xlsx) {
      if (rows.length > 100000 ||
          rows.any((r) => r.any((v) => '$v'.length > 32000))) {
        throw StateError('report_export_format_limit');
      }
      final workbook = Excel.createExcel();
      final sheet = workbook[workbook.tables.keys.first];
      for (final row in rows) {
        sheet.appendRow(
          row
              .map(
                (v) => v is int
                    ? IntCellValue(v)
                    : v is double
                    ? DoubleCellValue(v)
                    : TextCellValue('${v ?? ''}'),
              )
              .toList(),
        );
      }
      final bytes = await workbook.encodeAsync();
      if (bytes == null) throw StateError('report_export_encoding_failed');
      return Uint8List.fromList(bytes);
    }
    if (rows.length > 10000 ||
        rows.any((r) => r.any((v) => '$v'.length > 1500))) {
      throw StateError('report_export_format_limit');
    }
    return FinancialReportPrint.encode(snapshot);
  }

  static Future<bool> save({
    required String fileName,
    required FinancialExportFormat format,
    required Uint8List bytes,
    required void Function() assertCurrent,
  }) async {
    assertCurrent();
    final location = await getSaveLocation(
      suggestedName: fileName,
      acceptedTypeGroups: [
        XTypeGroup(label: format.name.toUpperCase(), extensions: [format.name]),
      ],
    );
    if (location == null) return false;
    assertCurrent(); // Save dialogs can outlive a session/company switch.
    final file = XFile.fromData(
      bytes,
      name: fileName,
      mimeType: switch (format) {
        FinancialExportFormat.csv => 'text/csv',
        FinancialExportFormat.json => 'application/json',
        FinancialExportFormat.pdf => 'application/pdf',
        FinancialExportFormat.xlsx =>
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      },
    );
    await file.saveTo(location.path);
    return true;
  }
}

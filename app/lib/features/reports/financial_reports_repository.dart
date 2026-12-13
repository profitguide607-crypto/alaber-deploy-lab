import '../../core/database/repository_write_scope.dart';
import '../../core/database/local_entity_store.dart';
import '../auth/auth_repository.dart';

import 'package:dio/dio.dart';

import 'local_financial_reports.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/offline_repository_support.dart';
import '../../core/session/session_providers.dart';

part 'financial_reports_scope.dart';

class ReportCompany {
  const ReportCompany({
    required this.id,
    required this.code,
    required this.nameAr,
    required this.nameEn,
    required this.functionalCurrency,
  });
  final String id, code, nameAr, nameEn, functionalCurrency;
  factory ReportCompany.fromJson(Map<String, dynamic> j) => ReportCompany(
    id: j['id'].toString(),
    code: j['code'].toString(),
    nameAr: (j['name_ar'] ?? j['code']).toString(),
    nameEn: (j['name_en'] ?? j['code']).toString(),
    functionalCurrency: (j['functional_currency'] ?? '').toString(),
  );
}

class _FinancialReportsImplementation {
  _FinancialReportsImplementation(this._ref);
  final Ref _ref;
  Future<OfflineRepositorySupport> get _local async =>
      OfflineRepositorySupport(await _ref.read(localDatabaseProvider.future));
  bool _offline(DioException e) =>
      e.type != DioExceptionType.cancel &&
      e.type != DioExceptionType.badCertificate &&
      (e.response == null || (e.response?.statusCode ?? 0) >= 500);
  List<Map<String, dynamic>> _rows(Object? x) => (x is List ? x : const [])
      .whereType<Map>()
      .map((e) => e.cast<String, dynamic>())
      .toList();
  Future<List<ReportCompany>> companies() async {
    if (_ref.read(sessionProvider).asData?.value?.isLocalOnly == true) {
      final user = _ref.read(sessionProvider).asData!.value!;
      return (await _local).store
          .list('company')
          .where((r) => user.hasPermissionFor('${r['id']}', 'reports:read'))
          .map(
            (r) => ReportCompany.fromJson({
              ...r,
              'functional_currency':
                  r['functional_currency'] ?? r['currency'] ?? '',
            }),
          )
          .toList();
    }
    try {
      final rows = _rows(
        (await _ref.read(dioProvider).get<List<dynamic>>('/companies')).data,
      );
      final l = await _local;
      for (final r in rows) {
        l.store.put(type: 'report_company', id: r['id'].toString(), payload: r);
      }
      return rows.map(ReportCompany.fromJson).toList();
    } on DioException catch (e) {
      if (!_offline(e)) rethrow;
      return (await _local).store
          .list('report_company')
          .map(ReportCompany.fromJson)
          .toList();
    }
  }

  Future<List<Map<String, dynamic>>> costCenters(String companyId) async {
    try {
      final rows = _rows(
        (await _ref
                .read(dioProvider)
                .get<List<dynamic>>('/companies/$companyId/cost-centers'))
            .data,
      );
      final l = await _local;
      for (final r in rows) {
        l.store.put(
          type: 'report_cost_center',
          id: '$companyId:${r['id']}',
          payload: {...r, '_company': companyId},
        );
      }
      return rows;
    } on DioException catch (e) {
      if (!_offline(e)) rethrow;
      return (await _local).store
          .list('report_cost_center')
          .where((r) => r['_company'] == companyId)
          .toList();
    }
  }

  Future<Map<String, dynamic>> report({
    required String kind,
    required List<String> companyIds,
    required String reportCurrency,
    required String from,
    required String to,
    required String asOf,
    String? costCenterId,
    String? customerId,
  }) async {
    final localReports = _ref.read(localFinancialReportsProvider);
    final localFlags = await Future.wait(companyIds.map(localReports.isLocal));
    if (localFlags.any((v) => v)) {
      if (!localFlags.every((v) => v)) {
        throw StateError('mixed_local_online_report');
      }
      return localReports.report(
        kind: kind,
        companies: companyIds,
        currency: reportCurrency,
        from: from,
        to: to,
        asOf: asOf,
        customerId: customerId,
        costCenterId: costCenterId,
      );
    }
    if (!const {
      'trial-balance',
      'profit-and-loss',
      'balance-sheet',
      'sales-tax',
    }.contains(kind)) {
      throw ArgumentError.value(kind, 'kind', 'Unsupported financial report');
    }
    final q = <String, dynamic>{
      'companies': companyIds.join(','),
      'reportCurrency': reportCurrency,
      if (kind == 'balance-sheet') 'asOf': asOf,
      if (kind != 'balance-sheet') 'from': from,
      if (kind != 'balance-sheet') 'to': to,
      'costCenterId': ?costCenterId,
      'customerId': ?customerId,
    };
    final key = '$kind:${q.toString()}';
    if (kind == 'sales-tax') {
      // Tax reconciliation must be fresh. Never present a cached report as current ledger acceptance.
      return (await _ref
                  .read(dioProvider)
                  .get<Map<String, dynamic>>(
                    '/reports/consolidated/sales-tax',
                    queryParameters: q,
                  ))
              .data ??
          (throw const FormatException('Empty tax report'));
    }
    try {
      final r =
          (await _ref
                  .read(dioProvider)
                  .get<Map<String, dynamic>>(
                    '/reports/consolidated/$kind',
                    queryParameters: q,
                  ))
              .data ??
          {};
      (await _local).store.put(type: 'financial_report', id: key, payload: r);
      return {...r, 'dataFreshness': 'fresh_server'};
    } on DioException catch (e) {
      if (!_offline(e)) rethrow;
      final r = (await _local).store.get('financial_report', key);
      if (r == null) rethrow;
      return {...r, 'dataFreshness': 'cached_offline'};
    }
  }

  Future<String> exportReport({
    required String kind,
    required List<String> companyIds,
    required String reportCurrency,
    required String from,
    required String to,
    required String asOf,
    String? costCenterId,
    String? customerId,
  }) async {
    if (kind == 'sales-tax' || kind == 'customer-aging') {
      return _reportAsCsv(
        await report(
          kind: kind,
          companyIds: companyIds,
          reportCurrency: reportCurrency,
          from: from,
          to: to,
          asOf: asOf,
          costCenterId: costCenterId,
          customerId: customerId,
        ),
      );
    }
    if (companyIds.isNotEmpty &&
        await _ref
            .read(localFinancialReportsProvider)
            .isLocal(companyIds.first)) {
      return _reportAsCsv(
        await report(
          kind: kind,
          companyIds: companyIds,
          reportCurrency: reportCurrency,
          from: from,
          to: to,
          asOf: asOf,
          customerId: customerId,
          costCenterId: costCenterId,
        ),
      );
    }
    final q = <String, dynamic>{
      'companies': companyIds.join(','),
      'reportCurrency': reportCurrency,
      if (kind == 'balance-sheet') 'asOf': asOf,
      if (kind != 'balance-sheet') 'from': from,
      if (kind != 'balance-sheet') 'to': to,
      'costCenterId': ?costCenterId,
      'customerId': ?customerId,
    };
    final key = '$kind:${q.toString()}';
    final local = await _local;
    try {
      final csv =
          (await _ref
                  .read(dioProvider)
                  .get<String>(
                    '/reports/consolidated/$kind/export',
                    queryParameters: q,
                    options: Options(responseType: ResponseType.plain),
                  ))
              .data ??
          '';
      if (csv.isNotEmpty) {
        local.store.put(
          type: 'financial_export',
          id: key,
          payload: {'csv': csv},
        );
      }
      return _neutralizeCsv(csv);
    } on DioException catch (e) {
      if (!_offline(e)) rethrow;
      final cached = local.store.get('financial_export', key);
      if (cached != null && cached['csv']?.toString().isNotEmpty == true) {
        return _neutralizeCsv(cached['csv'].toString());
      }
      final report = local.store.get('financial_report', key);
      return report == null ? '' : _reportAsCsv(report);
    }
  }

  String _reportAsCsv(Map<String, dynamic> report) {
    if (report['kind'] == 'customer-aging') {
      const columns = [
        'customerId',
        'currency',
        'asOf',
        'age0to30Minor',
        'age31to60Minor',
        'age61to90Minor',
        'age91plusMinor',
        'receivableMinor',
        'customerCreditMinor',
        'ledgerClosingMinor',
      ];
      return [
        columns.map(_csvCell).join(','),
        for (final row in (report['rows'] as List).cast<Map>())
          columns.map((key) => _csvCell(row[key] ?? '')).join(','),
      ].join('\r\n');
    }
    if (report['basis'] == 'recognition_journal_date') {
      const columns = [
        'companyId',
        'documentId',
        'entryId',
        'occurredAt',
        'documentType',
        'currency',
        'netSalesMinor',
        'discountMinor',
        'expectedTaxMinor',
        'ledgerTaxMinor',
        'reconciliationDifferenceMinor',
        'reviewRequired',
        'reconciled',
      ];
      final lines = <String>[columns.map(_csvCell).join(',')];
      for (final row in (report['rows'] as List? ?? []).whereType<Map>()) {
        lines.add(columns.map((key) => _csvCell(row[key] ?? '')).join(','));
      }
      lines.add(
        [
          _csvCell(
            'Basis: recognition journal date; not a statutory filing; amounts in minor units',
          ),
          ...List.filled(columns.length - 1, ''),
        ].join(','),
      );
      for (final entry in (report['totals'] as Map).entries) {
        lines.add(
          [
            _csvCell(entry.key),
            _csvCell(entry.value),
            ...List.filled(columns.length - 2, ''),
          ].join(','),
        );
      }
      return '${lines.join('\n')}\n';
    }
    final rows = <List<String>>[];
    final values = (report['rows'] as List? ?? const []).whereType<Map>().map(
      (row) => row.cast<String, dynamic>(),
    );
    for (final row in values) {
      rows.add(
        row.entries
            .map((entry) => '${entry.key}=${entry.value ?? ''}')
            .toList(),
      );
    }
    final totals = (report['totals'] as Map?)?.cast<String, dynamic>();
    if (totals != null) {
      rows.add(
        totals.entries
            .map((entry) => '${entry.key}=${entry.value ?? ''}')
            .toList(),
      );
    }
    if (rows.isEmpty) return '';
    final width = rows.map((row) => row.length).reduce((a, b) => a > b ? a : b);
    final out = <String>[];
    for (final row in rows) {
      final padded = [...row, ...List.filled(width - row.length, '')];
      out.add(padded.map(_csvCell).join(','));
    }
    return '${out.join('\n')}\n';
  }

  String _csvCell(Object value) {
    var text = value.toString();
    if (RegExp(r'^[\s\x00-\x1f]*[=+\-@]').hasMatch(text)) text = "'$text";
    return text.contains(',') || text.contains('"') || text.contains('\n')
        ? '"${text.replaceAll('"', '""')}"'
        : text;
  }

  String _neutralizeCsv(String csv) {
    final rows = <List<String>>[];
    var row = <String>[];
    var cell = StringBuffer();
    var quoted = false;
    for (var i = 0; i < csv.length; i++) {
      final char = csv[i];
      if (quoted && char == '"' && i + 1 < csv.length && csv[i + 1] == '"') {
        cell.write('"');
        i++;
      } else if (char == '"') {
        quoted = !quoted;
      } else if (!quoted && (char == ',' || char == '\n' || char == '\r')) {
        row.add(cell.toString());
        cell = StringBuffer();
        if (char != ',') {
          rows.add(row);
          row = <String>[];
          if (char == '\r' && i + 1 < csv.length && csv[i + 1] == '\n') i++;
        }
      } else {
        cell.write(char);
      }
    }
    if (cell.length > 0 || row.isNotEmpty) {
      row.add(cell.toString());
      rows.add(row);
    }
    return rows.map((r) => r.map(_csvCell).join(',')).join('\n');
  }
}

final financialReportsRepositoryProvider = Provider<FinancialReportsRepository>(
  (ref) => FinancialReportsRepository(ref),
);
final financialReportCompaniesProvider = FutureProvider<List<ReportCompany>>((
  ref,
) {
  ref.watch(sessionProvider);
  ref.watch(localDatabaseProvider);
  return ref.watch(financialReportsRepositoryProvider).companies();
});
final financialCostCentersProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>((ref, c) {
      ref.watch(sessionProvider);
      ref.watch(localDatabaseProvider);
      return ref.watch(financialReportsRepositoryProvider).costCenters(c);
    });

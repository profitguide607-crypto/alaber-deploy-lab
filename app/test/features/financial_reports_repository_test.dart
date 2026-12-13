import 'dart:convert';
import 'dart:typed_data';

import 'package:app/core/session/session_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/features/reports/financial_reports_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

class ReportsAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final body = options.uri.path.endsWith('/companies')
        ? [
            {
              'id': 'co-1',
              'code': 'AB',
              'name_ar': 'العابر',
              'name_en': 'AlABER',
              'functional_currency': 'SAR',
            },
          ]
        : options.uri.path.endsWith('/cost-centers')
        ? [
            {
              'id': 'cc-1',
              'code': 'BR-1',
              'name_ar': 'الفرع',
              'name_en': 'Branch',
            },
          ]
        : {
            'reportCurrency': 'SAR',
            'rows': [],
            'totals': {'balanced': true},
          };
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _ReportSession extends SessionController {
  @override
  Future<SessionUser?> build() async => const SessionUser(
    id: "report-test",
    email: "report@example.invalid",
    companyRoles: {
      "co-1": CompanyRoleScope(permissions: ["reports:read"]),
      "co-2": CompanyRoleScope(permissions: ["reports:read"]),
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('financial reports use authorized company and consolidated read routes with exact filters', () async {
    final adapter = ReportsAdapter();
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
      ..httpClientAdapter = adapter;
    final container = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(dio),
        sessionProvider.overrideWith(_ReportSession.new),
        localDatabaseProvider.overrideWith((ref) async => database),
      ],
    );
    addTearDown(() {
      container.dispose();
      database.close();
    });
    await container.read(sessionProvider.future);
    await container.read(localDatabaseProvider.future);
    final companies = await container.read(
      financialReportCompaniesProvider.future,
    );
    expect(companies.single.functionalCurrency, 'SAR');
    final centers = await container.read(
      financialCostCentersProvider('co-1').future,
    );
    expect(centers.single['id'], 'cc-1');
    final repository = container.read(financialReportsRepositoryProvider);
    await repository.report(
      kind: 'trial-balance',
      companyIds: ['co-1'],
      reportCurrency: 'SAR',
      from: '2026-01-01',
      to: '2026-01-31',
      asOf: '2026-01-31',
      costCenterId: 'cc-1',
    );
    await repository.report(
      kind: 'balance-sheet',
      companyIds: ['co-1', 'co-2'],
      reportCurrency: 'USD',
      from: '2026-01-01',
      to: '2026-01-31',
      asOf: '2026-01-31',
    );
    expect(adapter.requests.map((request) => request.uri.path), [
      '/v1/companies',
      '/v1/companies/co-1/cost-centers',
      '/v1/reports/consolidated/trial-balance',
      '/v1/reports/consolidated/balance-sheet',
    ]);
    expect(
      adapter.requests[2].queryParameters,
      containsPair('companies', 'co-1'),
    );
    expect(
      adapter.requests[2].queryParameters,
      containsPair('reportCurrency', 'SAR'),
    );
    expect(
      adapter.requests[2].queryParameters,
      containsPair('from', '2026-01-01'),
    );
    expect(
      adapter.requests[2].queryParameters,
      containsPair('costCenterId', 'cc-1'),
    );
    expect(
      adapter.requests[3].queryParameters,
      containsPair('companies', 'co-1,co-2'),
    );
    expect(
      adapter.requests[3].queryParameters,
      containsPair('asOf', '2026-01-31'),
    );
    expect(adapter.requests[3].queryParameters, isNot(contains('from')));
  });
}

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/reports/financial_reports_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

class _ReportAdapter implements HttpClientAdapter {
  bool offline = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (offline) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
        error: const SocketException('offline'),
      );
    }
    return ResponseBody.fromString(
      jsonEncode({
        'rows': [
          {
            '=1+1': 'formula equals',
            '+1+1': 'formula plus',
            '-1+1': 'formula minus',
            '  @SUM(A1:A2)': 'formula at',
            'code': '4000',
            'amountMinor': 1250,
          },
        ],
        'totals': {'netIncomeMinor': 1250},
      }),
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
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('offline export falls back to the cached report projection', () async {
    final adapter = _ReportAdapter();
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
    final repository = container.read(financialReportsRepositoryProvider);
    await repository.report(
      kind: 'profit-and-loss',
      companyIds: ['co-1'],
      reportCurrency: 'JOD',
      from: '2026-01-01',
      to: '2026-01-31',
      asOf: '2026-01-31',
    );
    adapter.offline = true;

    final csv = await repository.exportReport(
      kind: 'profit-and-loss',
      companyIds: ['co-1'],
      reportCurrency: 'JOD',
      from: '2026-01-01',
      to: '2026-01-31',
      asOf: '2026-01-31',
    );

    expect(csv, contains('code=4000'));
    expect(csv, contains('netIncomeMinor=1250'));
    expect(csv, contains("'=1+1=formula equals"));
    expect(csv, contains("'+1+1=formula plus"));
    expect(csv, contains("'-1+1=formula minus"));
    expect(csv, contains("'  @SUM(A1:A2)=formula at"));
  });
}

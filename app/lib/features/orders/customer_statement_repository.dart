import '../reports/customer_statement_response.dart';
import '../../core/database/repository_write_scope.dart';
import '../../core/database/local_entity_store.dart';
import '../auth/auth_repository.dart';

import 'package:dio/dio.dart';

import '../reports/local_financial_reports.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/offline_repository_support.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';

class StatementCompany {
  const StatementCompany({
    required this.id,
    required this.code,
    required this.nameAr,
    required this.nameEn,
    required this.currency,
  });
  final String id, code, nameAr, nameEn, currency;
  factory StatementCompany.fromJson(Map<String, dynamic> j) => StatementCompany(
    id: j['id'].toString(),
    code: j['code'].toString(),
    nameAr: (j['name_ar'] ?? j['code']).toString(),
    nameEn: (j['name_en'] ?? j['code']).toString(),
    currency: (j['functional_currency'] ?? j['currency'] ?? '').toString(),
  );
  String label(bool ar) => ar ? nameAr : nameEn;
}

class StatementCustomer {
  const StatementCustomer({
    required this.id,
    required this.name,
    required this.type,
    required this.creditStatus,
    this.email,
    this.phone,
  });
  final String id, name, type, creditStatus;
  final String? email, phone;
  factory StatementCustomer.fromJson(Map<String, dynamic> j) =>
      StatementCustomer(
        id: j['id'].toString(),
        name: (j['display_name'] ?? '').toString(),
        type: (j['customer_type'] ?? '').toString(),
        creditStatus: (j['credit_status'] ?? '').toString(),
        email: j['email']?.toString(),
        phone: j['phone']?.toString(),
      );
}

class CustomerLedgerRow {
  const CustomerLedgerRow({
    required this.number,
    required this.date,
    required this.description,
    required this.debitMinor,
    required this.creditMinor,
  });
  final String number, date, description;
  final int debitMinor, creditMinor;
  factory CustomerLedgerRow.fromJson(Map<String, dynamic> j) =>
      CustomerLedgerRow(
        number: (j['entry_number'] ?? '').toString(),
        date: (j['occurred_at'] ?? '').toString(),
        description: (j['description'] ?? '').toString(),
        debitMinor: (j['debit_minor'] as num?)?.toInt() ?? 0,
        creditMinor: (j['credit_minor'] as num?)?.toInt() ?? 0,
      );
}

class CustomerStatement {
  const CustomerStatement({
    required this.customer,
    required this.openingMinor,
    required this.debitMinor,
    required this.creditMinor,
    required this.closingMinor,
    required this.rows,
  });
  final StatementCustomer customer;
  final int openingMinor, debitMinor, creditMinor, closingMinor;
  final List<CustomerLedgerRow> rows;
  factory CustomerStatement.fromJson(Map<String, dynamic> j) {
    CustomerStatementResponse.validate(j);
    return CustomerStatement(
      customer: StatementCustomer.fromJson(
        Map<String, dynamic>.from(j['customer'] as Map),
      ),
      openingMinor: (j['openingBalanceMinor'] as num?)?.toInt() ?? 0,
      debitMinor: (j['totalDebitMinor'] as num?)?.toInt() ?? 0,
      creditMinor: (j['totalCreditMinor'] as num?)?.toInt() ?? 0,
      closingMinor: (j['closingBalanceMinor'] as num?)?.toInt() ?? 0,
      rows: (j['rows'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => CustomerLedgerRow.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

class _CustomerStatementImplementation {
  _CustomerStatementImplementation(this._ref);
  final Ref _ref;
  Future<OfflineRepositorySupport> get _local async =>
      OfflineRepositorySupport(await _ref.read(localDatabaseProvider.future));
  bool _offline(DioException e) =>
      e.type != DioExceptionType.cancel &&
      e.type != DioExceptionType.badCertificate &&
      (e.response == null || (e.response?.statusCode ?? 0) >= 500);

  // R177: وضع «أونلاين فقط» يمنع القراءة من الكاش المحلي عند فشل السيرفر.
  bool get _requiresRemoteTruth =>
      _ref.read(networkSettingsProvider).mode == NetworkMode.onlineOnly;
  Future<List<StatementCompany>> companies() async {
    if (_ref.read(sessionProvider).asData?.value?.isLocalOnly == true) {
      return (await _local).store
          .list('company')
          .map(StatementCompany.fromJson)
          .where(
            (c) => _ref
                .read(sessionProvider)
                .asData!
                .value!
                .hasPermissionFor(c.id, 'accounting:read'),
          )
          .toList();
    }
    try {
      final rows =
          ((await _ref.read(dioProvider).get<List<dynamic>>('/companies'))
                      .data ??
                  const [])
              .whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList();
      final l = await _local;
      for (final r in rows) {
        l.store.put(
          type: 'statement_company',
          id: r['id'].toString(),
          payload: r,
        );
      }
      return rows
          .map(StatementCompany.fromJson)
          .where((x) => x.currency.isNotEmpty)
          .toList();
    } on DioException catch (e) {
      if (!_offline(e) || _requiresRemoteTruth) rethrow;
      final l = await _local;
      var rows = l.store.list('statement_company');
      if (rows.isEmpty) {
        rows = l.store.list('company');
        for (final r in rows) {
          r['name'] = r['name'] ?? r['name_ar'] ?? r['id'];
        }
      }
      return rows
          .map(StatementCompany.fromJson)
          .where((x) => x.currency.isNotEmpty)
          .toList();
    }
  }

  Future<List<StatementCustomer>> customers(
    String companyId,
    String query,
  ) async {
    final reports = _ref.read(localFinancialReportsProvider);
    if (await reports.isLocal(companyId)) {
      await reports.authorize(companyId, permission: 'accounting:read');
      return (await _local).store
          .list('customer')
          .where(
            (r) =>
                r['company_id'] == companyId &&
                (query.trim().isEmpty ||
                    r.toString().toLowerCase().contains(
                      query.trim().toLowerCase(),
                    )),
          )
          .map(
            (r) => StatementCustomer.fromJson({
              ...r,
              'display_name': r['name'] ?? r['display_name'],
              'customer_type': r['customer_type'] ?? r['kind'],
            }),
          )
          .toList();
    }
    try {
      final rows =
          ((await _ref
                          .read(dioProvider)
                          .get<List<dynamic>>(
                            '/companies/$companyId/customers',
                            queryParameters: {'q': query, 'limit': 100},
                          ))
                      .data ??
                  const [])
              .whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList();
      final l = await _local;
      for (final r in rows) {
        l.store.put(
          type: 'statement_customer',
          id: '$companyId:${r['id']}',
          payload: {...r, '_company': companyId},
        );
      }
      return rows.map(StatementCustomer.fromJson).toList();
    } on DioException catch (e) {
      if (!_offline(e) || _requiresRemoteTruth) rethrow;
      final rows = (await _local).store
          .list('statement_customer')
          .where((r) => r['_company'] == companyId);
      return rows
          .where(
            (r) =>
                query.trim().isEmpty ||
                r.toString().toLowerCase().contains(query.toLowerCase()),
          )
          .map(StatementCustomer.fromJson)
          .toList();
    }
  }

  Future<CustomerStatement> statement({
    required String companyId,
    required String customerId,
    required String from,
    required String to,
  }) async {
    final reports = _ref.read(localFinancialReportsProvider);
    if (await reports.isLocal(companyId)) {
      return CustomerStatement.fromJson(
        await reports.statement(companyId, customerId, from, to),
      );
    }
    final key = '$companyId:$customerId:$from:$to';
    try {
      final r =
          (await _ref
                  .read(dioProvider)
                  .get<Map<String, dynamic>>(
                    '/companies/$companyId/customers/${Uri.encodeComponent(customerId)}/statement',
                    queryParameters: {'from': from, 'to': to},
                  ))
              .data ??
          {};
      (await _local).store.put(type: 'customer_statement', id: key, payload: r);
      return CustomerStatement.fromJson(r);
    } on DioException catch (e) {
      if (!_offline(e) || _requiresRemoteTruth) rethrow;
      final r = (await _local).store.get('customer_statement', key);
      if (r == null) rethrow;
      return CustomerStatement.fromJson(r);
    }
  }
}

class CustomerStatementRepository extends _CustomerStatementImplementation {
  CustomerStatementRepository(super.ref);
  bool _allowed([String? company]) {
    try {
      final session = _ref.read(sessionProvider).asData?.value;
      final db = _ref.read(localDatabaseProvider).asData?.value;
      if (session == null || db == null || db.isClosed) return false;
      final saved = session.isLocalOnly
          ? LocalEntityStore(db).get('session_user', session.id)
          : null;
      if (session.isLocalOnly && saved == null) return false;
      final actor = saved == null ? session : SessionUser.fromJson(saved);
      return actor.isActive &&
          !actor.isGuest &&
          !actor.mustChangePassword &&
          (company == null
              ? actor.hasPermissionInAnyCompany('accounting:read')
              : actor.hasPermissionFor(company, 'accounting:read'));
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<StatementCompany>> companies() =>
      runRepositoryWork(_ref, () async {
        final rows = await super.companies();
        return rows
            .where((row) => row.currency.isNotEmpty && _allowed(row.id))
            .toList();
      }, isAllowed: () => _allowed());
  @override
  Future<List<StatementCustomer>> customers(String companyId, String query) =>
      runRepositoryWork(
        _ref,
        () => super.customers(companyId, query),
        isAllowed: () => _allowed(companyId),
      );
  @override
  Future<CustomerStatement> statement({
    required String companyId,
    required String customerId,
    required String from,
    required String to,
  }) => runRepositoryWork(
    _ref,
    () => super.statement(
      companyId: companyId,
      customerId: customerId,
      from: from,
      to: to,
    ),
    isAllowed: () => _allowed(companyId),
  );
}

final customerStatementRepositoryProvider =
    Provider<CustomerStatementRepository>(
      (ref) => CustomerStatementRepository(ref),
    );
typedef CustomerSearch = ({String companyId, String query});
typedef CustomerStatementQuery = ({
  String companyId,
  String customerId,
  String from,
  String to,
});
final statementCompaniesProvider = FutureProvider<List<StatementCompany>>((
  ref,
) {
  ref.watch(sessionProvider);
  ref.watch(localDatabaseProvider);
  return ref.watch(customerStatementRepositoryProvider).companies();
});
final statementCustomersProvider =
    FutureProvider.family<List<StatementCustomer>, CustomerSearch>((ref, q) {
      ref.watch(sessionProvider);
      ref.watch(localDatabaseProvider);
      return ref
          .watch(customerStatementRepositoryProvider)
          .customers(q.companyId, q.query);
    });
final customerStatementProvider =
    FutureProvider.family<CustomerStatement, CustomerStatementQuery>((ref, q) {
      ref.watch(sessionProvider);
      ref.watch(localDatabaseProvider);
      return ref
          .watch(customerStatementRepositoryProvider)
          .statement(
            companyId: q.companyId,
            customerId: q.customerId,
            from: q.from,
            to: q.to,
          );
    });

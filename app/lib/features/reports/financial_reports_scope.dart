part of 'financial_reports_repository.dart';

class FinancialReportsRepository extends _FinancialReportsImplementation {
  FinancialReportsRepository(super.ref);
  SessionUser? _actor() {
    try {
      final user = _ref.read(sessionProvider).asData?.value;
      final db = _ref.read(localDatabaseProvider).asData?.value;
      if (user == null ||
          db == null ||
          user.isGuest ||
          !user.isActive ||
          user.mustChangePassword) {
        return null;
      }
      if (!user.isLocalOnly) return user;
      final row = LocalEntityStore(db).get('session_user', user.id);
      if (row == null) return null;
      final fresh = SessionUser.fromJson(row);
      return fresh.isActive && !fresh.mustChangePassword ? fresh : null;
    } catch (_) {
      return null;
    }
  }

  bool canExportSnapshot(List<String> companies) =>
      companies.isNotEmpty && _allowed(companies);

  bool _allowed(List<String> companies) {
    final actor = _actor();
    return actor != null &&
        companies.every((c) => actor.hasPermissionFor(c, 'reports:read'));
  }

  Future<T> _work<T>(List<String> companies, Future<T> Function() action) =>
      runRepositoryWork(_ref, action, isAllowed: () => _allowed(companies));
  @override
  Future<List<ReportCompany>> companies() => _work(const [], () async {
    final rows = await super.companies();
    final actor = _actor();
    return rows
        .where((r) => actor?.hasPermissionFor(r.id, 'reports:read') == true)
        .toList();
  });
  @override
  Future<List<Map<String, dynamic>>> costCenters(String companyId) =>
      _work([companyId], () => super.costCenters(companyId));
  @override
  Future<Map<String, dynamic>> report({
    required String kind,
    required List<String> companyIds,
    required String reportCurrency,
    required String from,
    required String to,
    required String asOf,
    String? costCenterId,
    String? customerId,
  }) {
    final companies = List<String>.unmodifiable(companyIds);
    if (companies.isEmpty || !RegExp(r'^[A-Z]{3}$').hasMatch(reportCurrency)) {
      throw StateError('report_scope_and_currency_required');
    }
    return _work(
      companies,
      () => super.report(
        kind: kind,
        companyIds: companies,
        reportCurrency: reportCurrency,
        from: from,
        to: to,
        asOf: asOf,
        costCenterId: costCenterId,
        customerId: customerId,
      ),
    );
  }

  @override
  Future<String> exportReport({
    required String kind,
    required List<String> companyIds,
    required String reportCurrency,
    required String from,
    required String to,
    required String asOf,
    String? costCenterId,
    String? customerId,
  }) {
    final companies = List<String>.unmodifiable(companyIds);
    if (companies.isEmpty || !RegExp(r'^[A-Z]{3}$').hasMatch(reportCurrency)) {
      throw StateError('report_scope_and_currency_required');
    }
    return _work(
      companies,
      () => super.exportReport(
        kind: kind,
        companyIds: companies,
        reportCurrency: reportCurrency,
        from: from,
        to: to,
        asOf: asOf,
        costCenterId: costCenterId,
        customerId: customerId,
      ),
    );
  }
}

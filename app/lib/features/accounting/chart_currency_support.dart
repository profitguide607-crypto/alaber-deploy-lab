part of 'chart_of_accounts_repository.dart';

class ChartOfAccountsRepository extends _ChartOfAccountsImplementation {
  ChartOfAccountsRepository(super.ref);
  bool _allowed(String company, {bool write = false, bool manage = false}) {
    try {
      final user = _ref.read(sessionProvider).asData?.value;
      final db = _ref.read(localDatabaseProvider).asData?.value;
      if (user == null ||
          db == null ||
          user.isGuest ||
          !user.isActive ||
          user.mustChangePassword ||
          _ref.read(selectedCompanyProvider) != company) {
        return false;
      }
      final saved = user.isLocalOnly
          ? LocalEntityStore(db).get('session_user', user.id)
          : null;
      final actor = saved == null ? user : SessionUser.fromJson(saved);
      return (!user.isLocalOnly || saved != null) &&
          actor.isActive &&
          !actor.mustChangePassword &&
          actor.hasPermissionFor(
            company,
            manage
                ? 'companies:manage'
                : write
                ? 'accounting:write'
                : 'accounting:read',
          );
    } catch (_) {
      return false;
    }
  }

  Future<T> _work<T>(
    String company,
    Future<T> Function() action, {
    bool write = false,
    bool manage = false,
  }) => runRepositoryWork(
    _ref,
    action,
    isAllowed: () => _allowed(company, write: write, manage: manage),
  );
  @override
  Future<List<Map<String, dynamic>>> accounts(String companyId) =>
      _work(companyId, () => super.accounts(companyId));
  @override
  Future<Map<String, dynamic>> createAccount(
    String companyId,
    Map<String, dynamic> input,
  ) => _work(
    companyId,
    () => super.createAccount(companyId, Map.of(input)),
    write: true,
  );
  @override
  Future<Map<String, dynamic>> updateAccount(
    String companyId,
    String accountId,
    Map<String, dynamic> input,
  ) => _work(
    companyId,
    () => super.updateAccount(companyId, accountId, Map.of(input)),
    write: true,
  );
  @override
  Future<void> setAccountStatus(
    String companyId,
    String accountId,
    bool isActive,
  ) => _work(
    companyId,
    () => super.setAccountStatus(companyId, accountId, isActive),
    write: true,
  );

  Future<List<String>> currencies(
    String company,
    String id,
  ) => _work(company, () async {
    if (await _isLocalCompany(company)) {
      final row = (await _local).store.get('ledger_account', id);
      if (row == null || row['_company'] != company) {
        throw StateError('account_scope_mismatch');
      }
      return paymentCurrencyCodes(
        row['currencies'] ?? row['supported_currencies'] ?? row['currency'],
      );
    }
    final rows =
        (await _ref
                .read(dioProvider)
                .get<List<dynamic>>(
                  '/companies/${Uri.encodeComponent(company)}/accounts/${Uri.encodeComponent(id)}/currencies',
                ))
            .data ??
        [];
    return rows
        .whereType<Map>()
        .where((r) => r['is_active'] == 1 || r['is_active'] == true)
        .map((r) => r['currency'].toString())
        .toList();
  });
  Future<void> addCurrency(
    String company,
    String id,
    String code,
  ) => _work(company, () async {
    final normalized = code.trim().toUpperCase();
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(normalized)) {
      throw StateError('currency_required');
    }
    if (await _isLocalCompany(company)) {
      final local = await _local;
      final row = local.store.get('ledger_account', id);
      if (row == null ||
          row['_company'] != company ||
          !(row['is_posting'] == true || row['is_posting'] == 1) ||
          row['is_active'] == 0 ||
          row['is_active'] == false) {
        throw StateError('active_posting_account_required');
      }
      local.store.database.transaction(() {
        final existing = local.store
            .list('currency')
            .where((r) => (r['code'] ?? r['id']) == normalized)
            .firstOrNull;
        if (existing != null &&
            (existing['is_active'] == 0 || existing['is_active'] == false)) {
          throw StateError('currency_not_registered');
        }
        if (existing == null) {
          final known = supportedCurrency(normalized);
          if (known == null) throw StateError('currency_not_registered');
          local.store.put(
            type: 'currency',
            id: normalized,
            payload: {
              'id': normalized,
              'code': normalized,
              'name_ar': known.nameAr,
              'name_en': known.nameEn,
              'minor_unit': known.minorUnit,
              'is_active': 1,
            },
          );
        }
        final codes = paymentCurrencyCodes(
          row['currencies'] ?? row['supported_currencies'] ?? row['currency'],
        ).toSet()..add(normalized);
        local.store.put(
          type: 'ledger_account',
          id: id,
          payload: {
            ...row,
            'currency_mode': 'multi',
            'currencies': codes.toList(),
            'supported_currencies': codes.join(','),
          },
        );
      });
    } else {
      await _ref
          .read(dioProvider)
          .post(
            '/companies/${Uri.encodeComponent(company)}/accounts/${Uri.encodeComponent(id)}/currencies',
            data: {'currency': normalized},
          );
    }
  }, manage: true);
}

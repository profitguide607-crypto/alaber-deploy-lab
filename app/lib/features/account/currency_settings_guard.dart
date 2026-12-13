part of 'currency_settings_repository.dart';

extension CurrencySettingsMutations on CurrencySettingsRepository {
  SupportedCurrency? _definition(String code) {
    final normalized = code.trim().toUpperCase();
    final db = _ref.read(localDatabaseProvider).asData?.value;
    if (db != null) {
      final raw = db.entityRecord('currency', normalized);
      if (raw?['deleted'] == 1) return null;
      final row = LocalEntityStore(db).get('currency', normalized);
      if (row != null) return registeredCurrency(row);
    }
    return supportedCurrency(normalized);
  }

  void _ensureLocalCurrencyMetadata(
    OfflineRepositorySupport local,
    String code,
    String actor,
  ) {
    final definition = _definition(code);
    if (definition == null) {
      throw StateError('currency_definition_requires_review');
    }
    final old = local.store.get('currency', code);
    if (old != null) {
      final digits = old['minor_unit'];
      if ((old['code'] ?? old['id']) != code ||
          digits is! int ||
          digits < 0 ||
          digits > 4 ||
          old['is_active'] == false ||
          old['is_active'] == 0) {
        throw StateError('currency_definition_requires_review');
      }
      return; // Never rewrite a user-defined or historically used precision.
    }
    if (local.database.hasOutstandingSyncOperation('currency', code)) {
      throw StateError('currency_definition_pending_sync');
    }
    local.store.put(
      type: 'currency',
      id: code,
      payload: {
        'code': code,
        'minor_unit': definition.minorUnit,
        'name_ar': definition.nameAr,
        'name_en': definition.nameEn,
        'source': 'explicit_local_rate_approval',
        'registered_by': actor,
      },
    );
    if (local.store.get('currency', code)?['minor_unit'] !=
        definition.minorUnit) {
      throw StateError('currency_definition_write_not_persisted');
    }
  }

  bool _canManage(String company, String actor) {
    final db = _ref.read(localDatabaseProvider).asData?.value;
    final user = _ref.read(sessionProvider).asData?.value;
    if (db == null ||
        user == null ||
        user.id != actor ||
        user.isGuest ||
        !user.isActive ||
        user.mustChangePassword ||
        _ref.read(selectedCompanyProvider) != company) {
      return false;
    }
    final localCompany = LocalEntityStore(db).get('company', company);
    if ((localCompany?['local_only'] == true ||
            localCompany?['local_only'] == 1) &&
        !user.isLocalOnly) {
      return false;
    }
    final saved = user.isLocalOnly
        ? LocalEntityStore(db).get('session_user', actor)
        : null;
    if (user.isLocalOnly && saved == null) return false;
    final live = saved == null ? user : SessionUser.fromJson(saved);
    return live.id == actor &&
        live.isActive &&
        !live.isGuest &&
        !live.mustChangePassword &&
        live.hasPermissionFor(company, 'companies:manage');
  }

  Future<Map<String, dynamic>> setFunctionalCurrency(
    String companyId,
    String currency,
  ) {
    final actor = _ref.read(sessionProvider).asData?.value?.id ?? '';
    return runRepositoryWork(_ref, () async {
      final local = await _local;
      final row = local.store.get('company', companyId);
      final old = row?['functional_currency'] ?? row?['currency'];
      if (row?['local_only'] == true || row?['local_only'] == 1) {
        final hasActivity =
            [
              'catalog_journal_entry',
              'catalog_stock_move',
              'purchase_invoice',
              'local_sales_invoice',
              'supplier_ledger_entry',
            ].any(
              (type) => local.store
                  .list(type)
                  .any((r) => (r['company_id'] ?? r['_company']) == companyId),
            );
        if (hasActivity && old != currency) {
          throw StateError('functional_currency_history_locked');
        }
        _ensureLocalCurrencyMetadata(local, currency, actor);
      }
      return _setFunctionalCurrency(companyId, currency);
    }, isAllowed: () => _canManage(companyId, actor));
  }

  Future<ExchangeRate> setRate({
    required String companyId,
    required String functionalCurrency,
    required String currency,
    required String rate,
    DateTime? validFrom,
  }) {
    final actor = _ref.read(sessionProvider).asData?.value?.id ?? '';
    return runRepositoryWork(_ref, () async {
      final local = await _local;
      final company = local.store.get('company', companyId);
      final base = company?['functional_currency'] ?? company?['currency'];
      if (base != functionalCurrency) {
        throw StateError('functional_currency_changed');
      }
      final when = (validFrom ?? DateTime.now()).toUtc();
      if (when.isAfter(DateTime.now().toUtc())) {
        throw StateError('exchange_rate_future_invalid');
      }
      return _setRate(
        companyId: companyId,
        functionalCurrency: functionalCurrency,
        currency: currency,
        rate: rate,
        validFrom: when,
      );
    }, isAllowed: () => _canManage(companyId, actor));
  }
}

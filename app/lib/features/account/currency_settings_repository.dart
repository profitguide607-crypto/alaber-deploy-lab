import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/database/repository_write_scope.dart';
import '../auth/auth_repository.dart';
import '../../core/database/offline_repository_support.dart';
import '../../core/local_offline/local_offline_config.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';

import 'currency_settings_models.dart';
import 'currency_rate_scope.dart';
import 'currency_catalog_repository.dart' show registeredCurrency;

export 'currency_settings_models.dart';

part 'currency_settings_guard.dart';

class CurrencySettingsRepository {
  CurrencySettingsRepository(this._ref);
  static const companyEntityType = 'company_currency';
  static const rateEntityType = 'exchange_rate';

  final Ref _ref;

  Future<OfflineRepositorySupport> get _local async =>
      OfflineRepositorySupport(await _ref.read(localDatabaseProvider.future));

  bool get _networkAllowed =>
      !localOfflineReview && _ref.read(networkSettingsProvider).allowsNetwork;
  bool get _syncEnabled => _ref.read(networkSettingsProvider).syncEnabled;

  bool _isLocalOnly(String companyId) {
    final store = LocalEntityStore(
      _ref.read(localDatabaseProvider).requireValue,
    );
    final row = store.get('company', companyId);
    // The company directory is authoritative; a missing currency projection
    // must never turn a local company into a remote write destination.
    return row?['local_only'] == true || row?['local_only'] == 1;
  }

  Future<CurrencySettingsSnapshot> get(String companyId) async {
    if (companyId.trim().isEmpty) {
      return const CurrencySettingsSnapshot(
        companyId: '',
        functionalCurrency: null,
        rates: [],
        fromLocal: true,
        status: 'unavailable',
      );
    }
    final cached = await _readLocal(companyId);
    if (_isLocalOnly(companyId) || !_networkAllowed) {
      return cached;
    }
    if (cached.hasLocalData) {
      unawaited(_refreshQuiet(companyId));
      return cached;
    }
    try {
      return await _refresh(companyId);
    } on DioException catch (error) {
      if (!_isTransient(error)) rethrow;
      return cached;
    }
  }

  Future<CurrencySettingsSnapshot> _readLocal(String companyId) async {
    final local = await _local;
    final company =
        local.store.get(companyEntityType, companyId) ??
        local.store.get('company', companyId);
    final rawCurrency =
        company?['functional_currency'] ??
        company?['functionalCurrency'] ??
        company?['currency'];
    final currency = _definition('$rawCurrency')?.code;
    final rawUpdatedAt =
        company?['currency_updated_at'] ??
        company?['updated_at'] ??
        company?['updatedAt'];
    final updatedAt = rawUpdatedAt == null
        ? null
        : DateTime.tryParse('$rawUpdatedAt')?.toUtc();
    final status =
        company?['currency_status']?.toString() ??
        (company?['local_only'] == true
            ? 'local_only'
            : (!_syncEnabled ? 'sync_disabled' : 'offline'));
    final rates = <ExchangeRate>[];
    var excludedRateScopes = 0;
    for (final row in local.store.list(rateEntityType)) {
      final owner = row['_company'] ?? row['company_id'] ?? row['companyId'];
      if (owner?.toString() != companyId) continue;
      if (!CurrencyRateScope.matches(
        row,
        company: companyId,
        functionalCurrency: currency,
      )) {
        excludedRateScopes++;
        continue;
      }
      final code = row['currency']?.toString().toUpperCase();
      if (code == null || _definition(code) == null) continue;
      try {
        final validFrom = DateTime.parse(
          '${row['validFrom'] ?? row['valid_from'] ?? row['effectiveAt']}',
        ).toUtc();
        final numerator = row['numerator'];
        final denominator = row['denominator'];
        rates.add(
          ExchangeRate(
            companyId: companyId,
            currency: code,
            rate: CurrencyRateValue.fromIntegers(numerator, denominator),
            validFrom: validFrom,
            pending:
                row['local_pending'] == true || row['sync_status'] == 'pending',
          ),
        );
      } on FormatException {
        // Ignore malformed local rows rather than breaking an offline screen.
      } on ArgumentError {
        // Ignore malformed local rows rather than breaking an offline screen.
      }
    }
    rates.sort((a, b) => b.validFrom.compareTo(a.validFrom));
    return CurrencySettingsSnapshot(
      companyId: companyId,
      functionalCurrency: currency,
      rates: List.unmodifiable(rates),
      excludedRateScopes: excludedRateScopes,
      fromLocal: true,
      source: company?['currency_source']?.toString() ?? 'local',
      updatedAt: updatedAt,
      status: status,
    );
  }

  Future<CurrencySettingsSnapshot> _refresh(String companyId) async {
    final dio = _ref.read(dioProvider);
    // These are the server's actual contracts: /catalog/companies provides
    // the company's functional currency, /companies/:id/currencies exposes
    // available currencies, and /quote returns the effective rational rate.
    final companies =
        (await dio.get<List<dynamic>>('/catalog/companies')).data ??
        const <dynamic>[];
    final company = companies
        .whereType<Map>()
        .cast<Map<String, dynamic>>()
        .firstWhere(
          (row) => '${row['id']}' == companyId,
          orElse: () => <String, dynamic>{},
        );
    // Load the shared registered catalog before interpreting a custom base.
    final registered =
        (await dio.get<List<dynamic>>('/currencies')).data ?? const <dynamic>[];
    final localCatalog = await _local;
    for (final row in registered.whereType<Map>()) {
      final definition = registeredCurrency(Map<String, dynamic>.from(row));
      if (definition != null) {
        localCatalog.store.put(
          type: 'currency',
          id: definition.code,
          payload: Map<String, dynamic>.from(row),
        );
      }
    }
    final base = _definition(
      '${company['currency'] ?? company['functional_currency']}',
    );
    if (base == null) {
      throw const FormatException('العملة الوظيفية غير متاحة من السيرفر');
    }
    final available =
        (await dio.get<List<dynamic>>('/companies/$companyId/currencies'))
            .data ??
        const <dynamic>[];
    final now = DateTime.now().toUtc();
    final rates = <ExchangeRate>[];
    for (final raw in available.whereType<Map>()) {
      final code = _definition('${raw['code']}')?.code;
      if (code == null || code == base.code) continue;
      try {
        final quote = await dio.post<Map<String, dynamic>>(
          '/companies/$companyId/currencies/quote',
          data: {
            'fromCurrency': base.code,
            'toCurrency': code,
            'amountMinor': 1,
            'asOf': now.toIso8601String(),
          },
        );
        final body = quote.data ?? const <String, dynamic>{};
        final target = body['targetRate'];
        if (target is! Map) continue;
        final effectiveAt = DateTime.tryParse('${target['effectiveAt']}')
            ?.toUtc();
        if (effectiveAt == null) continue;
        rates.add(
          ExchangeRate(
            companyId: companyId,
            currency: code,
            rate: CurrencyRateValue.fromIntegers(
              target['numerator'],
              target['denominator'],
            ),
            validFrom: effectiveAt,
          ),
        );
      } on DioException catch (error) {
        // A missing historical rate is a permanent per-currency 4xx and must
        // not make the rest of the live currency catalog look offline.
        if (_isTransient(error)) rethrow;
      }
    }
    final local = await _local;
    final payload = <String, dynamic>{
      'company_id': companyId,
      'functional_currency': base.code,
      'currency_source': 'api',
      'currency_updated_at': now.toIso8601String(),
      'currency_status': 'current',
    };
    local.store.put(type: companyEntityType, id: companyId, payload: payload);
    for (final rate in rates) {
      final id =
          '$companyId:${rate.currency}:${rate.validFrom.toIso8601String()}';
      local.store.put(
        type: rateEntityType,
        id: id,
        payload: {
          ...rate.toJson(),
          '_company': companyId,
          'base_currency': base.code,
        },
      );
    }
    return _readLocal(companyId);
  }

  Future<void> _refreshQuiet(String companyId) async {
    try {
      await _refresh(companyId);
    } catch (_) {
      // A background refresh never invalidates already usable local data.
    }
  }

  Future<Map<String, dynamic>> _setFunctionalCurrency(
    String companyId,
    String currency,
  ) async {
    final code = _definition(currency)?.code;
    if (code == null) throw ArgumentError('العملة غير مدعومة');
    final local = await _local;
    final operationId = local.operationId('company-currency');
    final optimistic = <String, dynamic>{
      'companyId': companyId,
      'currency': code,
      'company_id': companyId,
      'functional_currency': code,
      'functionalCurrency': code,
      'local_pending': true,
      'sync_status': 'pending',
    };
    final localOnly = _isLocalOnly(companyId);
    local.store.put(
      type: companyEntityType,
      id: companyId,
      payload: {
        ...optimistic,
        'local_only': localOnly,
        'currency_source': 'local',
        'currency_status': localOnly ? 'local_only' : 'sync_disabled',
        'currency_updated_at': DateTime.now().toUtc().toIso8601String(),
      },
    );
    if (!localOnly && _syncEnabled) {
      // The server applies this through the sync-domain contract; do not use
      // a guessed PATCH endpoint that is not declared by the server.
      local.store.putAndQueue(
        type: companyEntityType,
        id: companyId,
        payload: optimistic,
        operationId: operationId,
        operation: 'update',
        requestHash: 'company-currency:$companyId:$code',
      );
    }
    final company =
        local.store.get('company', companyId) ?? const <String, dynamic>{};
    local.store.put(
      type: 'company',
      id: companyId,
      payload: {
        ...company,
        'id': companyId,
        'currency': code,
        'functional_currency': code,
        'functionalCurrency': code,
        'local_only': localOnly,
        'currency_source': 'local',
        'currency_status': localOnly ? 'local_only' : 'sync_disabled',
        'currency_updated_at': DateTime.now().toUtc().toIso8601String(),
      },
    );
    return {
      ...optimistic,
      'local_only': localOnly,
      'sync_disabled': !_syncEnabled,
    };
  }

  Future<ExchangeRate> _setRate({
    required String companyId,
    required String functionalCurrency,
    required String currency,
    required String rate,
    DateTime? validFrom,
  }) async {
    final base = _definition(functionalCurrency)?.code;
    final code = _definition(currency)?.code;
    if (base == null || code == null) throw ArgumentError('العملة غير مدعومة');
    if (base == code) throw ArgumentError('لا يلزم إدخال معدل للعملة الوظيفية');
    final value = CurrencyRateValue.fromDecimal(rate);
    final effective = (validFrom ?? DateTime.now()).toUtc();
    final validFromText = effective.toIso8601String();
    final id = '$companyId:$code:$validFromText';
    final local = await _local;
    final operationId = local.operationId('exchange-rate');
    final optimistic = <String, dynamic>{
      'companyId': companyId,
      'company_id': companyId,
      '_company': companyId,
      'currency': code,
      'base_currency': base,
      'baseCurrency': base,
      ...value.toJson(),
      'validFrom': validFromText,
      'local_pending': true,
      'sync_status': 'pending',
    };
    final localOnly = _isLocalOnly(companyId);
    if (localOnly) {
      final actor = _ref.read(sessionProvider).asData!.value!.id;
      final approved = <String, dynamic>{
        ...optimistic,
        'id': id,
        'local_pending': false,
        'sync_status': 'local_only',
        'approval_status': 'approved',
        'approved_by': actor,
        'approval_scope': 'local_company_manager',
      };
      local.database.transaction(() {
        _ensureLocalCurrencyMetadata(local, code, actor);
        if (local.store.get(rateEntityType, id) != null ||
            local.database.hasOutstandingSyncOperation(rateEntityType, id)) {
          throw StateError('exchange_rate_history_conflict');
        }
        local.store.put(type: rateEntityType, id: id, payload: approved);
        if (local.store.get(rateEntityType, id)?['approved_by'] != actor) {
          throw StateError('exchange_rate_write_not_persisted');
        }
        local.store.put(
          type: 'audit_event',
          id: 'exchange-rate:$id',
          payload: {
            'company_id': companyId,
            'actor_id': actor,
            'action': 'local_exchange_rate_approved',
            'rate_id': id,
            'at': DateTime.now().toUtc().toIso8601String(),
          },
        );
      });
      return ExchangeRate(
        companyId: companyId,
        currency: code,
        rate: value,
        validFrom: effective,
        pending: false,
      );
    }
    final shouldSync = !localOnly && _syncEnabled;
    if (shouldSync) {
      local.store.putAndQueue(
        type: rateEntityType,
        id: id,
        payload: optimistic,
        operationId: operationId,
        operation: 'set-rate',
        requestHash:
            'exchange-rate:$id:${value.numerator}/${value.denominator}',
      );
    } else {
      local.store.put(type: rateEntityType, id: id, payload: optimistic);
    }
    if (localOnly || !_syncEnabled || !_networkAllowed) {
      return ExchangeRate(
        companyId: companyId,
        currency: code,
        rate: value,
        validFrom: effective,
        pending: true,
      );
    }
    try {
      final response = await _ref
          .read(dioProvider)
          .post<Map<String, dynamic>>(
            '/companies/$companyId/currencies/rates',
            data: {
              'currency': code,
              'numerator': value.numerator,
              'denominator': value.denominator,
              'validFrom': validFromText,
            },
          );
      final body = <String, dynamic>{...optimistic, ...?response.data}
        ..remove('local_pending')
        ..remove('sync_status');
      final confirmed = _rateFromRow(companyId, body);
      local.database.markSyncResult(operationId, status: 'applied');
      final payload = confirmed.toJson()..['base_currency'] = base;
      _replace(local, rateEntityType, id, {...payload, '_company': companyId});
      return confirmed;
    } on DioException catch (error) {
      if (_isTransient(error)) {
        return ExchangeRate(
          companyId: companyId,
          currency: code,
          rate: value,
          validFrom: effective,
          pending: true,
        );
      }
      local.database.markSyncResult(
        operationId,
        status: 'dead_letter',
        error: error.message,
      );
      rethrow;
    }
  }

  ExchangeRate _rateFromRow(String companyId, Map<String, dynamic> row) {
    final code = _definition('${row['currency']}')?.code;
    if (code == null) throw const FormatException('العملة غير مدعومة');
    final value = CurrencyRateValue.fromIntegers(
      row['numerator'],
      row['denominator'],
    );
    final rawDate = row['validFrom'] ?? row['valid_from'] ?? row['effectiveAt'];
    final date = DateTime.tryParse('$rawDate');
    if (date == null) throw const FormatException('تاريخ المعدل غير صالح');
    return ExchangeRate(
      companyId: companyId,
      currency: code,
      rate: value,
      validFrom: date.toUtc(),
      pending: row['local_pending'] == true,
    );
  }

  void _replace(
    OfflineRepositorySupport local,
    String type,
    String id,
    Map<String, dynamic> payload,
  ) {
    final current = local.database.entityRecord(type, id);
    local.database.upsertEntityRecord(
      entityType: type,
      entityId: id,
      version: (current?['version'] as num?)?.toInt() ?? 0,
      payload: payload,
    );
  }

  bool _isTransient(DioException error) =>
      error.response == null || (error.response?.statusCode ?? 0) >= 500;
}

final currencySettingsRepositoryProvider = Provider<CurrencySettingsRepository>(
  (ref) => CurrencySettingsRepository(ref),
);

final currencySettingsProvider =
    FutureProvider.family<CurrencySettingsSnapshot, String>(
      (ref, companyId) =>
          ref.watch(currencySettingsRepositoryProvider).get(companyId),
    );

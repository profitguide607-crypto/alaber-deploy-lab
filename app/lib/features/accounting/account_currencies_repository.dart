import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'payment_destination_store.dart';
import '../../core/session/session_providers.dart';

class AccountCurrencySupport {
  const AccountCurrencySupport({
    required this.currency,
    required this.isActive,
  });
  final String currency;
  final bool isActive;
  factory AccountCurrencySupport.fromJson(Map<String, dynamic> j) =>
      AccountCurrencySupport(
        currency: '${j['currency'] ?? ''}',
        isActive: j['is_active'] == true || j['is_active'] == 1,
      );
}

class AccountCurrenciesRepository {
  AccountCurrenciesRepository(this._ref);
  final Ref _ref;
  Future<List<AccountCurrencySupport>> list(
    String companyId,
    String type,
    String id,
  ) async {
    final local = _ref.read(paymentDestinationStoreProvider);
    if (await local.isLocal(companyId)) {
      await local.authorize(companyId);
      final store = await local.store;
      final row = store.get(
        type == 'bank' ? 'bank_account' : 'wallet_account',
        '$companyId:$id',
      );
      if (row == null) throw StateError('payment_account_not_found');
      return paymentCurrencyCodes(row['supported_currencies'])
          .map((c) => AccountCurrencySupport(currency: c, isActive: true))
          .toList();
    }
    final r = await _ref
        .read(dioProvider)
        .get<List<dynamic>>(
          '/companies/$companyId/${type == 'bank' ? 'bank' : 'wallet'}-accounts/$id/currencies',
        );
    return (r.data ?? const [])
        .whereType<Map>()
        .map((e) => AccountCurrencySupport.fromJson(e.cast<String, dynamic>()))
        .toList(growable: false);
  }

  Future<void> add(
    String companyId,
    String type,
    String id,
    String currency,
  ) async {
    if (await _localChange(companyId, type, id, currency, true)) return;
    await _ref
        .read(dioProvider)
        .post(
          '/companies/$companyId/${type == 'bank' ? 'bank' : 'wallet'}-accounts/$id/currencies',
          data: {'currency': currency.toUpperCase()},
        );
  }

  Future<void> remove(
    String companyId,
    String type,
    String id,
    String currency,
  ) async {
    if (await _localChange(companyId, type, id, currency, false)) return;
    await _ref
        .read(dioProvider)
        .patch(
          '/companies/$companyId/${type == 'bank' ? 'bank' : 'wallet'}-accounts/$id/currencies/${Uri.encodeComponent(currency)}',
          data: {'isActive': false},
        );
  }

  Future<bool> _localChange(
    String company,
    String type,
    String id,
    String currency,
    bool active,
  ) async {
    final local = _ref.read(paymentDestinationStoreProvider);
    if (!await local.isLocal(company)) return false;
    await local.authorize(company, write: true);
    final store = await local.store;
    final entityType = type == 'bank' ? 'bank_account' : 'wallet_account';
    final row = store.get(entityType, '$company:$id');
    if (row == null) throw StateError('payment_account_not_found');
    final ledger = store.get('ledger_account', '${row['ledger_account_id']}');
    final available = paymentCurrencyCodes(
      ledger?['currencies'] ?? ledger?['currency'],
    );
    final normalized = currency.trim().toUpperCase();
    if (active && !available.contains(normalized)) {
      throw StateError('payment_currency_mismatch');
    }
    final currencies = paymentCurrencyCodes(row['supported_currencies'])
        .toSet();
    if (active) {
      final registered = store
          .list('currency')
          .any((r) => '${r['code'] ?? r['id']}' == normalized);
      if (!registered) throw StateError('payment_currency_mismatch');
      currencies.add(normalized);
    } else {
      final inUse = store
          .list('payment_method')
          .any(
            (m) =>
                m['company_id'] == company &&
                m['destination_type'] == entityType &&
                m['destination_id'] == id &&
                m['currency'] == normalized &&
                m['is_active'] == true,
          );
      if (inUse) throw StateError('payment_currency_in_use');
      currencies.remove(normalized);
      if (currencies.isEmpty) throw StateError('payment_currency_required');
    }
    store.put(
      type: entityType,
      id: '$company:$id',
      payload: {...row, 'supported_currencies': currencies.join(',')},
    );
    return true;
  }
}

final accountCurrenciesRepositoryProvider =
    Provider<AccountCurrenciesRepository>(
      (ref) => AccountCurrenciesRepository(ref),
    );

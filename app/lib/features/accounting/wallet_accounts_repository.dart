import 'payment_destination_store.dart';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/offline_repository_support.dart';
import '../../core/session/session_providers.dart';

class WalletLedgerAccount {
  const WalletLedgerAccount({
    required this.id,
    required this.providerName,
    required this.accountLast4,
    required this.currency,
    required this.ledgerAccountId,
    required this.code,
    required this.nameAr,
    required this.nameEn,
    required this.isActive,
    required this.supportedCurrencies,
    this.appUrl = '',
    this.storeUrl = '',
    this.iconUrl = '',
  });
  final String appUrl, storeUrl, iconUrl;
  final String id,
      providerName,
      accountLast4,
      currency,
      ledgerAccountId,
      code,
      nameAr,
      nameEn;
  final List<String> supportedCurrencies;
  final bool isActive;
  factory WalletLedgerAccount.fromJson(
    Map<String, dynamic> j,
  ) => WalletLedgerAccount(
    appUrl: '${j['appUrl'] ?? j['app_url'] ?? ''}',
    storeUrl: '${j['storeUrl'] ?? j['store_url'] ?? ''}',
    iconUrl: '${j['iconUrl'] ?? j['icon_url'] ?? ''}',
    id: j['id'].toString(),
    providerName: (j['provider_name'] ?? j['providerName'] ?? '').toString(),
    accountLast4: (j['account_last4'] ?? j['accountLast4'] ?? '').toString(),
    currency: (j['currency'] ?? '').toString(),
    ledgerAccountId: (j['ledger_account_id'] ?? '').toString(),
    code: (j['ledger_code'] ?? j['code'] ?? '').toString(),
    nameAr: (j['name_ar'] ?? j['nameAr'] ?? '').toString(),
    nameEn: (j['name_en'] ?? j['nameEn'] ?? '').toString(),
    isActive: j['is_active'] == true || j['is_active'] == 1,
    supportedCurrencies: paymentCurrencyCodes(j['supported_currencies']),
  );
}

class WalletAccountsRepository {
  WalletAccountsRepository(this._ref);
  final Ref _ref;
  Future<OfflineRepositorySupport> get _local async =>
      OfflineRepositorySupport(await _ref.read(localDatabaseProvider.future));
  bool _offline(DioException e) =>
      e.response == null || (e.response?.statusCode ?? 0) >= 500;
  Future<List<WalletLedgerAccount>> list(String companyId) async {
    final local = _ref.read(paymentDestinationStoreProvider);
    if (await local.isLocal(companyId)) {
      return (await local.list(
        'wallet_account',
        companyId,
      )).map(WalletLedgerAccount.fromJson).toList();
    }
    try {
      final rows =
          ((await _ref
                          .read(dioProvider)
                          .get<List<dynamic>>(
                            '/companies/$companyId/wallet-accounts',
                          ))
                      .data ??
                  const [])
              .whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList();
      final l = await _local;
      for (final r in rows) {
        l.store.put(
          type: 'wallet_account',
          id: '$companyId:${r['id']}',
          payload: {...r, '_company': companyId},
        );
      }
      return rows.map(WalletLedgerAccount.fromJson).toList();
    } on DioException catch (e) {
      if (!_offline(e)) rethrow;
      return (await _local).store
          .list('wallet_account')
          .where((r) => r['_company'] == companyId)
          .map(WalletLedgerAccount.fromJson)
          .toList();
    }
  }

  Future<WalletLedgerAccount> create(
    String companyId,
    Map<String, dynamic> input,
  ) async {
    final local = _ref.read(paymentDestinationStoreProvider);
    input = await local.validate(companyId, input);
    if (await local.isLocal(companyId)) {
      return WalletLedgerAccount.fromJson(
        await local.create('wallet_account', companyId, input),
      );
    }
    try {
      final r =
          (await _ref
                  .read(dioProvider)
                  .post<Map<String, dynamic>>(
                    '/companies/$companyId/wallet-accounts',
                    data: input,
                  ))
              .data ??
          {};
      final id =
          r['id']?.toString() ??
          'local-${DateTime.now().microsecondsSinceEpoch}';
      (await _local).store.put(
        type: 'wallet_account',
        id: '$companyId:$id',
        payload: {...r, ...input, 'id': id, '_company': companyId},
      );
      return WalletLedgerAccount.fromJson({...r, ...input, 'id': id});
    } on DioException catch (e) {
      if (!_offline(e)) rethrow;
      final id = 'local-${DateTime.now().microsecondsSinceEpoch}';
      final p = {
        ...input,
        'id': id,
        '_company': companyId,
        'provider_name': input['providerName'],
        'account_last4': input['accountLast4'],
        'name_ar': input['nameAr'],
        'name_en': input['nameEn'],
        'is_active': true,
        'local_pending': true,
      };
      return WalletLedgerAccount.fromJson(
        (await _local).pending(
          type: 'wallet_account',
          id: '$companyId:$id',
          operation: 'create',
          payload: p,
        ),
      );
    }
  }

  Future<void> setActive(String companyId, String walletId, bool active) async {
    final local = _ref.read(paymentDestinationStoreProvider);
    if (await local.isLocal(companyId)) {
      return local.setActive('wallet_account', companyId, walletId, active);
    }
    try {
      await _ref
          .read(dioProvider)
          .patch(
            '/companies/$companyId/wallet-accounts/$walletId',
            data: {'isActive': active},
          );
    } on DioException catch (e) {
      if (!_offline(e)) rethrow;
      (await _local).pending(
        type: 'wallet_account',
        id: '$companyId:$walletId',
        operation: 'set-active',
        payload: {
          'id': walletId,
          '_company': companyId,
          'isActive': active,
          'is_active': active,
          'local_pending': true,
        },
      );
    }
  }
}

final walletAccountsRepositoryProvider = Provider<WalletAccountsRepository>(
  (ref) => WalletAccountsRepository(ref),
);
final walletAccountsProvider =
    FutureProvider.family<List<WalletLedgerAccount>, String>(
      (ref, companyId) =>
          ref.watch(walletAccountsRepositoryProvider).list(companyId),
    );

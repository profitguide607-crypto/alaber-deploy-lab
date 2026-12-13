import 'payment_destination_store.dart';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/offline_repository_support.dart';
import '../../core/session/session_providers.dart';

class BankLedgerAccount {
  const BankLedgerAccount({
    required this.id,
    required this.bankName,
    required this.accountLast4,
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
      bankName,
      accountLast4,
      ledgerAccountId,
      code,
      nameAr,
      nameEn;
  final bool isActive;
  final List<String> supportedCurrencies;
  factory BankLedgerAccount.fromJson(Map<String, dynamic> j) =>
      BankLedgerAccount(
        appUrl: '${j['appUrl'] ?? j['app_url'] ?? ''}',
        storeUrl: '${j['storeUrl'] ?? j['store_url'] ?? ''}',
        iconUrl: '${j['iconUrl'] ?? j['icon_url'] ?? ''}',
        id: j['id'].toString(),
        bankName: (j['bank_name'] ?? '').toString(),
        accountLast4: (j['account_last4'] ?? '').toString(),
        ledgerAccountId: (j['ledger_account_id'] ?? '').toString(),
        code: (j['ledger_code'] ?? j['code'] ?? '').toString(),
        nameAr: (j['name_ar'] ?? '').toString(),
        nameEn: (j['name_en'] ?? '').toString(),
        isActive: j['is_active'] == true || j['is_active'] == 1,
        supportedCurrencies: paymentCurrencyCodes(j['supported_currencies']),
      );
}

class BankAccountsRepository {
  BankAccountsRepository(this._ref);
  final Ref _ref;
  Future<OfflineRepositorySupport> get _local async =>
      OfflineRepositorySupport(await _ref.read(localDatabaseProvider.future));
  bool _offline(DioException e) =>
      e.response == null || (e.response?.statusCode ?? 0) >= 500;
  Future<List<BankLedgerAccount>> list(String companyId) async {
    final local = _ref.read(paymentDestinationStoreProvider);
    if (await local.isLocal(companyId)) {
      return (await local.list(
        'bank_account',
        companyId,
      )).map(BankLedgerAccount.fromJson).toList();
    }
    try {
      final rows =
          ((await _ref
                          .read(dioProvider)
                          .get<List<dynamic>>(
                            '/companies/$companyId/bank-accounts',
                          ))
                      .data ??
                  const [])
              .whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList();
      final l = await _local;
      for (final r in rows) {
        l.store.put(
          type: 'bank_account',
          id: '$companyId:${r['id']}',
          payload: {...r, '_company': companyId},
        );
      }
      return rows.map(BankLedgerAccount.fromJson).toList();
    } on DioException catch (e) {
      if (!_offline(e)) rethrow;
      return (await _local).store
          .list('bank_account')
          .where((r) => r['_company'] == companyId)
          .map(BankLedgerAccount.fromJson)
          .toList();
    }
  }

  Future<BankLedgerAccount> create(
    String companyId,
    Map<String, dynamic> input,
  ) async {
    final local = _ref.read(paymentDestinationStoreProvider);
    input = await local.validate(companyId, input);
    if (await local.isLocal(companyId)) {
      return BankLedgerAccount.fromJson(
        await local.create('bank_account', companyId, input),
      );
    }
    try {
      final r =
          (await _ref
                  .read(dioProvider)
                  .post<Map<String, dynamic>>(
                    '/companies/$companyId/bank-accounts',
                    data: input,
                  ))
              .data ??
          {};
      final id =
          r['id']?.toString() ??
          'local-${DateTime.now().microsecondsSinceEpoch}';
      (await _local).store.put(
        type: 'bank_account',
        id: '$companyId:$id',
        payload: {...r, ...input, 'id': id, '_company': companyId},
      );
      return BankLedgerAccount.fromJson({...r, ...input, 'id': id});
    } on DioException catch (e) {
      if (!_offline(e)) rethrow;
      final id = 'local-${DateTime.now().microsecondsSinceEpoch}';
      final p = {
        ...input,
        'id': id,
        '_company': companyId,
        'name_ar': input['nameAr'],
        'name_en': input['nameEn'],
        'bank_name': input['bankName'],
        'account_last4': input['accountLast4'],
        'is_active': true,
        'local_pending': true,
      };
      return BankLedgerAccount.fromJson(
        (await _local).pending(
          type: 'bank_account',
          id: '$companyId:$id',
          operation: 'create',
          payload: p,
        ),
      );
    }
  }

  Future<void> setActive(String companyId, String bankId, bool active) async {
    final local = _ref.read(paymentDestinationStoreProvider);
    if (await local.isLocal(companyId)) {
      return local.setActive('bank_account', companyId, bankId, active);
    }
    try {
      await _ref
          .read(dioProvider)
          .patch(
            '/companies/$companyId/bank-accounts/$bankId',
            data: {'isActive': active},
          );
    } on DioException catch (e) {
      if (!_offline(e)) rethrow;
      (await _local).pending(
        type: 'bank_account',
        id: '$companyId:$bankId',
        operation: 'set-active',
        payload: {
          'id': bankId,
          '_company': companyId,
          'isActive': active,
          'is_active': active,
          'local_pending': true,
        },
      );
    }
  }
}

final bankAccountsRepositoryProvider = Provider<BankAccountsRepository>(
  (ref) => BankAccountsRepository(ref),
);
final bankAccountsProvider =
    FutureProvider.family<List<BankLedgerAccount>, String>(
      (ref, companyId) =>
          ref.watch(bankAccountsRepositoryProvider).list(companyId),
    );

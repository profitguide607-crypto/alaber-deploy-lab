import '../../core/database/repository_write_scope.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/routing/app_preferences.dart';
import '../auth/auth_repository.dart';
import 'payment_destination_store.dart';
import '../account/currency_settings_models.dart';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/offline_repository_support.dart';
import '../../core/session/session_providers.dart';

part 'chart_currency_support.dart';

class _ChartOfAccountsImplementation {
  _ChartOfAccountsImplementation(this._ref);
  final Ref _ref;

  Future<OfflineRepositorySupport> get _local async =>
      OfflineRepositorySupport(await _ref.read(localDatabaseProvider.future));

  bool _offline(DioException e) =>
      e.type != DioExceptionType.cancel &&
      e.type != DioExceptionType.badCertificate &&
      (e.response == null || (e.response?.statusCode ?? 0) >= 500);

  Future<bool> _isLocalCompany(String companyId) async {
    final row = (await _local).store.get('company', companyId);
    return row?['local_only'] == true || row?['local_only'] == 1;
  }

  Future<List<Map<String, dynamic>>> accounts(String companyId) async {
    if (await _isLocalCompany(companyId)) return _localAccounts(companyId);
    try {
      final response = await _ref
          .read(dioProvider)
          .get<List<dynamic>>('/companies/$companyId/accounts');
      final rows = (response.data ?? const [])
          .whereType<Map>()
          .map((row) => row.cast<String, dynamic>())
          .toList();
      final local = await _local;
      for (final row in rows) {
        local.store.put(
          type: 'ledger_account',
          id: '$companyId:${row['id']}',
          payload: {...row, '_company': companyId},
        );
      }
      return rows;
    } on DioException catch (error) {
      if (!_offline(error)) rethrow;
      return _localAccounts(companyId);
    }
  }

  Future<List<Map<String, dynamic>>> _localAccounts(String companyId) async =>
      (await _local).store
          .list('ledger_account')
          .where((row) => row['_company'] == companyId)
          .toList();

  Future<Map<String, dynamic>> createAccount(
    String companyId,
    Map<String, dynamic> input,
  ) async {
    if (await _isLocalCompany(companyId)) {
      final local = await _local;
      final parentId = input['parentAccountId']?.toString() ?? '';
      final parent = local.store.get('ledger_account', parentId);
      if (parent == null ||
          parent['is_active'] == 0 ||
          parent['is_active'] == false ||
          parent['_company'] != companyId ||
          parent['is_posting'] == 1 ||
          parent['is_posting'] == true ||
          parent['account_type']?.toString() !=
              input['accountType']?.toString()) {
        throw StateError('invalid_local_account_parent');
      }
      final siblings = local.store
          .list('ledger_account')
          .where(
            (row) =>
                row['_company'] == companyId &&
                row['parent_account_id']?.toString() == parentId,
          );
      final parentCode = int.tryParse('${parent['code']}') ?? 0;
      final step = parent['parent_account_id'] == null ? 100 : 1;
      final next = siblings
          .map((row) => int.tryParse('${row['code']}'))
          .whereType<int>()
          .fold(parentCode + step, (max, code) {
            final candidate = code + step;
            return candidate > max ? candidate : max;
          });
      final id =
          '$companyId:local-account-${DateTime.now().microsecondsSinceEpoch}';
      final payload = <String, dynamic>{
        'id': id,
        'code': '$next',
        'name_ar': input['nameAr'],
        'name_en': input['nameEn'],
        'account_type': input['accountType'],
        'normal_balance': input['normalBalance'],
        'parent_account_id': parentId,
        'is_posting': input['isPosting'] == true ? 1 : 0,
        'is_active': 1,
        'currency_mode': input['currencyMode'] ?? 'multi',
        '_company': companyId,
      };
      local.store.put(type: 'ledger_account', id: id, payload: payload);
      return payload;
    }
    final response = await _ref
        .read(dioProvider)
        .post<Map<String, dynamic>>(
          '/companies/$companyId/accounts',
          data: input,
        );
    final result = response.data ?? const <String, dynamic>{};
    final local = await _local;
    local.store.put(
      type: 'ledger_account',
      id: '$companyId:${result['id']}',
      payload: {
        'id': result['id'],
        'code': result['code'],
        'name_ar': result['nameAr'],
        'name_en': result['nameEn'],
        'account_type': result['accountType'],
        'normal_balance': result['normalBalance'],
        'parent_account_id': result['parentAccountId'],
        'is_posting': result['isPosting'] == true ? 1 : 0,
        'is_active': 1,
        'currency_mode':
            result['currencyMode'] ?? input['currencyMode'] ?? 'multi',
        '_company': companyId,
      },
    );
    return result;
  }

  Future<Map<String, dynamic>> updateAccount(
    String companyId,
    String accountId,
    Map<String, dynamic> input,
  ) async {
    if (await _isLocalCompany(companyId)) {
      final local = await _local;
      final current = local.store.get('ledger_account', accountId);
      if (current == null || current['_company'] != companyId) {
        throw StateError('local_account_not_found');
      }
      final payload = <String, dynamic>{
        ...current,
        'name_ar': input['nameAr'],
        'name_en': input['nameEn'],
        'normal_balance': input['normalBalance'],
      };
      local.store.put(type: 'ledger_account', id: accountId, payload: payload);
      return payload;
    }
    final result =
        (await _ref
                .read(dioProvider)
                .patch<Map<String, dynamic>>(
                  '/companies/$companyId/accounts/$accountId',
                  data: input,
                ))
            .data ??
        {};
    final local = await _local;
    final current =
        local.store.get('ledger_account', '$companyId:$accountId') ?? {};
    local.store.put(
      type: 'ledger_account',
      id: '$companyId:$accountId',
      payload: {
        ...current,
        ...result,
        'name_ar': result['name_ar'] ?? result['nameAr'],
        'name_en': result['name_en'] ?? result['nameEn'],
        '_company': companyId,
      },
    );
    return result;
  }

  Future<void> setAccountStatus(
    String companyId,
    String accountId,
    bool isActive,
  ) async {
    if (await _isLocalCompany(companyId)) {
      final local = await _local;
      final current = local.store.get('ledger_account', accountId);
      if (current == null || current['_company'] != companyId) {
        throw StateError('local_account_not_found');
      }
      local.store.put(
        type: 'ledger_account',
        id: accountId,
        payload: {...current, 'is_active': isActive ? 1 : 0},
      );
      return;
    }
    await _ref
        .read(dioProvider)
        .patch<void>(
          '/companies/$companyId/accounts/$accountId/status',
          data: {'isActive': isActive},
        );
    final local = await _local;
    final current =
        local.store.get('ledger_account', '$companyId:$accountId') ?? {};
    local.store.put(
      type: 'ledger_account',
      id: '$companyId:$accountId',
      payload: {
        ...current,
        'is_active': isActive ? 1 : 0,
        '_company': companyId,
      },
    );
  }
}

final chartOfAccountsRepositoryProvider = Provider<ChartOfAccountsRepository>(
  (ref) => ChartOfAccountsRepository(ref),
);

final chartOfAccountsProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>((ref, companyId) {
      ref.watch(sessionProvider);
      ref.watch(selectedCompanyProvider);
      ref.watch(localDatabaseProvider);
      return ref.watch(chartOfAccountsRepositoryProvider).accounts(companyId);
    });

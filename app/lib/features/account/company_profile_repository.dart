import 'dart:async';

import 'package:dio/dio.dart';

import '../../core/database/repository_write_scope.dart';
import '../../core/widgets/image_reference_field.dart';
import '../accounting/payment_destination_store.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/offline_repository_support.dart';
import '../../core/local_offline/local_offline_config.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';

class CompanyProfileRepository {
  CompanyProfileRepository(this.ref);

  static const _entityType = 'company_profile';
  static const _requestToLocalField = <String, String>{
    'nameAr': 'name_ar',
    'nameEn': 'name_en',
    'logoUrl': 'logo_url',
    'addressLine': 'address_line',
    'city': 'city',
    'countryCode': 'country_code',
  };

  final Ref ref;

  Future<OfflineRepositorySupport> get _local async =>
      OfflineRepositorySupport(await ref.read(localDatabaseProvider.future));

  bool get _networkAllowed =>
      !localOfflineReview && ref.read(networkSettingsProvider).allowsNetwork;

  Future<Map<String, dynamic>> get(String companyId) async {
    final id = _companyId(companyId);
    if (id.isEmpty) return <String, dynamic>{};

    final local = await _local;
    final company = local.store.get('company', id);
    final cached = local.store.get(_entityType, id);
    if (company?['local_only'] == true) {
      return {...company!, ...?cached, ..._localFields(cached ?? {})};
    }
    if (cached != null) {
      if (_networkAllowed) unawaited(_refreshQuiet(id));
      return {...?company, ...cached, ..._localFields(cached)};
    }
    if (!_networkAllowed) return company ?? <String, dynamic>{};

    try {
      return await _refresh(id);
    } on DioException catch (error) {
      if (!_isOffline(error)) rethrow;
      return company ?? <String, dynamic>{};
    }
  }

  Future<Map<String, dynamic>> _refresh(String companyId) async {
    final response = await ref
        .read(dioProvider)
        .get<Map<String, dynamic>>('/companies/$companyId/profile');
    final profile = response.data ?? <String, dynamic>{};
    (await _local).store.put(
      type: _entityType,
      id: companyId,
      payload: profile,
    );
    return profile;
  }

  Future<void> _refreshQuiet(String companyId) async {
    try {
      await _refresh(companyId);
    } catch (_) {
      // A background refresh must not replace usable local data with an error.
    }
  }

  Future<Map<String, dynamic>> update(
    String companyId,
    Map<String, dynamic> body,
  ) => runRepositoryWork(
    ref,
    () => _update(companyId, Map.of(body)),
    isAllowed: () =>
        ref.read(paymentDestinationStoreProvider).mayManageNow(companyId),
  );

  Future<Map<String, dynamic>> _update(
    String companyId,
    Map<String, dynamic> body,
  ) async {
    final id = _companyId(companyId);
    if (id.isEmpty) throw ArgumentError.value(companyId, 'companyId');

    await ref.read(paymentDestinationStoreProvider).authorize(id, write: true);
    final local = await _local;
    final company = local.store.get('company', id) ?? <String, dynamic>{};
    if (validateImageReference(
          body['logoUrl']?.toString(),
          allowLocal: company['local_only'] == true,
        ) !=
        null) {
      throw StateError('invalid_company_logo');
    }
    final current = {...company, ...?local.store.get(_entityType, id)};
    final optimistic = <String, dynamic>{
      ...current,
      ...body,
      ..._localFields(body),
      'id': current['id'] ?? id,
      'companyId': id,
      'company_id': id,
      '_company': id,
      'local_pending': true,
      'sync_status': 'pending',
    };

    if (company['local_only'] == true) {
      final localProfile = <String, dynamic>{
        ...optimistic,
        'local_only': true,
        'sync_status': 'local_only',
      }..remove('local_pending');
      final store = local.store;
      store.database.transaction(() {
        // LocalEntityStore intentionally ignores writes with outstanding sync.
        // Reject before either write rather than reporting a partial save.
        if (store.database.hasOutstandingSyncOperation(_entityType, id) ||
            store.database.hasOutstandingSyncOperation('company', id)) {
          throw StateError('company_profile_pending_sync');
        }
        final canonical = {...company, ..._localFields(body)};
        for (final entry in _requestToLocalField.entries) {
          if (body.containsKey(entry.key) && canonical.containsKey(entry.key)) {
            canonical[entry.key] = body[entry.key];
          }
        }
        store.put(type: _entityType, id: id, payload: localProfile);
        store.put(type: 'company', id: id, payload: canonical);
      });
      return localProfile;
    }

    if (!_networkAllowed || !ref.read(networkSettingsProvider).syncEnabled) {
      throw StateError('company_profile_online_required');
    }

    try {
      final response = await ref
          .read(dioProvider)
          .patch<Map<String, dynamic>>('/companies/$id/profile', data: body);
      final confirmed = <String, dynamic>{...optimistic, ...?response.data};
      confirmed.addAll(_localFields(confirmed));
      confirmed.remove('local_pending');
      confirmed.remove('sync_status');
      local.store.put(type: _entityType, id: id, payload: confirmed);
      return confirmed;
    } on DioException catch (error) {
      if (!_isOffline(error)) rethrow;
      throw StateError('company_profile_online_required');
    }
  }

  Map<String, dynamic> _localFields(Map<String, dynamic> body) {
    final result = <String, dynamic>{};
    for (final entry in body.entries) {
      final localKey = _requestToLocalField[entry.key];
      if (localKey != null) result[localKey] = entry.value;
    }
    return result;
  }

  String _companyId(String companyId) => companyId.trim();

  bool _isOffline(DioException error) =>
      error.response == null || (error.response?.statusCode ?? 0) >= 500;
}

final companyProfileRepositoryProvider = Provider<CompanyProfileRepository>(
  (ref) => CompanyProfileRepository(ref),
);

final companyProfileProvider =
    FutureProvider.family<Map<String, dynamic>, String>(
      (ref, companyId) =>
          ref.watch(companyProfileRepositoryProvider).get(companyId),
    );

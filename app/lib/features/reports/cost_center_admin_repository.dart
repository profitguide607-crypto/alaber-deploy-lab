import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/database/repository_write_scope.dart';
import '../../core/networking/api_client.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'cost_center_result.dart';

/// Server-authoritative cost scope. No optimistic access grants, offline
/// mutations, cached scope fallback or synthetic local ID on a lost response.
class CostCenterAdminRepository {
  CostCenterAdminRepository(this._ref);
  final Ref _ref;
  String _segment(String id) {
    if (id.trim().isEmpty) throw StateError('cost_center_identity_missing');
    return Uri.encodeComponent(id);
  }

  Future<T> _work<T>(
    String company,
    String permission,
    Future<T> Function(Dio, LocalEntityStore) work,
  ) {
    final actor = _ref.read(sessionProvider).asData?.value;
    final network = _ref.read(networkSettingsProvider);
    final dio = _ref.read(dioProvider);
    final base = requireValidApiBaseUrl(dio.options.baseUrl);
    bool current() {
      try {
        return actor != null &&
            actor.isActive &&
            !actor.isGuest &&
            !actor.mustChangePassword &&
            !actor.isLocalOnly &&
            actor.hasPermissionFor(company, permission) &&
            _ref.read(selectedCompanyProvider) == company &&
            identical(actor, _ref.read(sessionProvider).asData?.value) &&
            identical(network, _ref.read(networkSettingsProvider)) &&
            identical(dio, _ref.read(dioProvider)) &&
            network.allowsNetwork &&
            base == normalizeApiBaseUrl(dio.options.baseUrl);
      } catch (_) {
        return false;
      }
    }

    if (!current()) {
      return Future.error(
        StateError('cost_center_authorized_online_context_required'),
      );
    }
    return runRepositoryWork(_ref, () async {
      final db = await _ref.read(localDatabaseProvider.future);
      final store = LocalEntityStore(db);
      final owner = store.get('company', company);
      if (!current() ||
          db.requiresRestoreReview ||
          owner == null ||
          [true, 1].contains(owner['local_only']) ||
          [false, 0].contains(owner['is_active'])) {
        throw StateError('cost_center_server_authority_required');
      }
      // Historical optimistic entries are retained, never auto-replayed here.
      for (final type in ['cost_center', 'cost_assignment', 'cost_access']) {
        if (store
            .list(type)
            .any(
              (r) =>
                  (r['_company'] == company || r['companyId'] == company) &&
                  r['local_pending'] == true,
            )) {
          throw StateError('cost_center_legacy_pending_requires_review');
        }
      }
      return work(dio, store);
    }, isAllowed: current);
  }

  Future<List<Map<String, dynamic>>> _list(String company, String resource) =>
      _work(company, 'accounting:read', (dio, _) async {
        final data = (await dio.get<List<dynamic>>(
          '/companies/${_segment(company)}/$resource',
          options: Options(followRedirects: false),
        )).data;
        if (data == null || data.any((r) => r is! Map)) {
          throw StateError('cost_center_response_invalid');
        }
        final rows = data
            .map((r) => Map<String, dynamic>.from(r as Map))
            .toList();
        final ids = <String>{};
        for (final row in rows) {
          if (row['id'] is! String ||
              (row['id'] as String).isEmpty ||
              !ids.add(row['id'] as String) ||
              row['company_id'] != null && row['company_id'] != company ||
              row['_company'] != null && row['_company'] != company) {
            throw StateError('cost_center_scope_invalid');
          }
        }
        // No cache writes: an old cached list cannot establish current access scope.
        return rows;
      });
  Future<List<Map<String, dynamic>>> centers(String company) =>
      _list(company, 'cost-centers');
  Future<List<Map<String, dynamic>>> warehouses(String company) =>
      _list(company, 'warehouses');

  Future<CostCenterOutcome> _mutate(
    String company,
    Future<void> Function(Dio) send,
  ) => _work(company, 'companies:manage', (dio, _) async {
    try {
      await send(dio);
      return CostCenterOutcome.acknowledged;
    } on DioException catch (e) {
      if ([400, 401, 403, 404, 409, 422].contains(e.response?.statusCode)) {
        rethrow;
      }
      throw const CostCenterUncertain();
    }
  });
  Future<CostCenterOutcome> create(String company, Map<String, dynamic> body) {
    final draft = Map<String, dynamic>.unmodifiable(body);
    return _mutate(company, (dio) async {
      final response = await dio.post(
        '/companies/${_segment(company)}/cost-centers',
        data: draft,
        options: Options(followRedirects: false),
      );
      CostCenterAcknowledgement.create(response.data, company, draft);
    });
  }

  Future<CostCenterOutcome> assignWarehouse(
    String company,
    String warehouse,
    String? center,
  ) => _mutate(company, (dio) async {
    final response = await dio.patch(
      '/companies/${_segment(company)}/warehouses/${_segment(warehouse)}/cost-center',
      data: {'costCenterId': center},
      options: Options(followRedirects: false),
    );
    CostCenterAcknowledgement.assignment(
      response.data,
      company,
      warehouse,
      center,
    );
  });
  Future<CostCenterOutcome> grant(String company, String center, String user) =>
      _access(company, center, user, false);
  Future<CostCenterOutcome> revoke(
    String company,
    String center,
    String user,
  ) => _access(company, center, user, true);
  Future<CostCenterOutcome> _access(
    String company,
    String center,
    String user,
    bool revoke,
  ) => _mutate(company, (dio) async {
    final path =
        '/companies/${_segment(company)}/cost-centers/${_segment(center)}/access/${_segment(user)}';
    final response = revoke
        ? await dio.delete(path, options: Options(followRedirects: false))
        : await dio.post(path, options: Options(followRedirects: false));
    CostCenterAcknowledgement.access(
      response.data,
      company,
      center,
      user,
      revoke,
    );
  });
}

final costCenterAdminRepositoryProvider = Provider<CostCenterAdminRepository>(
  CostCenterAdminRepository.new,
);
final adminCostCentersProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>((ref, c) {
      ref.watch(sessionProvider);
      ref.watch(selectedCompanyProvider);
      ref.watch(localDatabaseProvider);
      ref.watch(networkSettingsProvider);
      ref.watch(dioProvider);
      return ref.watch(costCenterAdminRepositoryProvider).centers(c);
    });
final adminCostCenterWarehousesProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>((ref, c) {
      ref.watch(sessionProvider);
      ref.watch(selectedCompanyProvider);
      ref.watch(localDatabaseProvider);
      ref.watch(networkSettingsProvider);
      ref.watch(dioProvider);
      return ref.watch(costCenterAdminRepositoryProvider).warehouses(c);
    });

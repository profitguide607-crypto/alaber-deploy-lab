import 'inventory_local_projection.dart';

import 'dart:convert';

import '../../core/database/repository_write_scope.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/networking/api_client.dart';
import 'inventory_command_attempt.dart';
import 'inventory_attempt_barrier.dart';
import 'inventory_review_snapshot.dart';
import '../reports/local_financial_reports.dart';

import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/offline_repository_support.dart';
import '../../core/session/session_providers.dart';

part 'inventory_command_scope.dart';
part 'inventory_attempt_persistence.dart';
part 'inventory_attempt_review.dart';
part 'inventory_repository_reads.dart';

class InventoryAdminRepository {
  InventoryAdminRepository(this._ref);
  final Ref _ref;
  Future<OfflineRepositorySupport> get _local async =>
      OfflineRepositorySupport(await _ref.read(localDatabaseProvider.future));
  bool _offline(DioException e) =>
      e.response == null || (e.response?.statusCode ?? 0) >= 500;
  bool _isLocalOnly(OfflineRepositorySupport local, String companyId) {
    final company = local.store.get('company', companyId);
    final marker = company?['local_only'] ?? company?['localOnly'];
    return marker == true ||
        marker == 1 ||
        marker?.toString().toLowerCase() == 'true';
  }

  Future<List<Map<String, dynamic>>> warehouses(String companyId) => _read(
    '/companies/$companyId/warehouses',
    'warehouse',
    companyId,
    localOnlyCompanyId: companyId,
  );
  Future<List<Map<String, dynamic>>> valuation(String companyId) => _read(
    '/companies/$companyId/reports/inventory-valuation',
    'inventory_valuation',
    companyId,
    localOnlyCompanyId: companyId,
  );
  Future<List<Map<String, dynamic>>> stockVariants(
    String companyId, {
    String query = '',
  }) async {
    final rows = await _read(
      '/companies/$companyId/inventory/variants',
      'stock_variant',
      companyId,
      query: query.trim().isEmpty ? null : {'q': query.trim()},
      localOnlyCompanyId: companyId,
    );
    return query.trim().isEmpty
        ? rows
        : rows
              .where(
                (r) => r.toString().toLowerCase().contains(query.toLowerCase()),
              )
              .toList();
  }

  Future<List<Map<String, dynamic>>> movements(
    String companyId,
    String warehouseId,
  ) => _read(
    '/companies/$companyId/warehouses/$warehouseId/inventory/movements',
    'inventory_movement',
    '$companyId:$warehouseId',
    query: const {'limit': 100},
    localOnlyCompanyId: companyId,
  );
  Future<List<Map<String, dynamic>>> auditTrail(
    String companyId,
    String warehouseId,
  ) => _read(
    '/companies/$companyId/warehouses/$warehouseId/inventory/audit',
    'inventory_audit',
    '$companyId:$warehouseId',
    query: const {'limit': 100},
    localOnlyCompanyId: companyId,
  );
  Future<Map<String, dynamic>> receiveStock(
    String companyId,
    String warehouseId,
    Map<String, dynamic> data,
    String key,
  ) => _inventoryWork(companyId, warehouseId, data, key, receipt: true);
  Future<Map<String, dynamic>> adjustStock(
    String companyId,
    String warehouseId,
    String variantId,
    Map<String, dynamic> data,
    String key,
  ) => _inventoryWork(
    companyId,
    warehouseId,
    data,
    key,
    receipt: false,
    variant: variantId,
  );
  Future<Map<String, dynamic>> _receiveStockRaw(
    String companyId,
    String warehouseId,
    Map<String, dynamic> data,
    String key,
    void Function(Map<String, dynamic>) verify,
  ) async {
    final local = await _local;
    if (_isLocalOnly(local, companyId)) {
      return _storeLocalMovement(
        local,
        companyId,
        warehouseId,
        data,
        key,
        operation: 'receive_stock',
      );
    }
    return _write(
      '/companies/${Uri.encodeComponent(companyId)}/warehouses/${Uri.encodeComponent(warehouseId)}/inventory/receipts',
      'inventory_receipt',
      '$companyId:$warehouseId:$key',
      data,
      key,
      companyId: companyId,
      warehouseId: warehouseId,
      verify: verify,
    );
  }

  Future<Map<String, dynamic>> _adjustStockRaw(
    String companyId,
    String warehouseId,
    String variantId,
    Map<String, dynamic> data,
    String key,
    void Function(Map<String, dynamic>) verify,
  ) async {
    final local = await _local;
    if (_isLocalOnly(local, companyId)) {
      return _storeLocalMovement(
        local,
        companyId,
        warehouseId,
        data,
        key,
        operation: 'adjust_stock',
        variantId: variantId,
      );
    }
    return _write(
      '/companies/${Uri.encodeComponent(companyId)}/warehouses/${Uri.encodeComponent(warehouseId)}/inventory/adjustments/${Uri.encodeComponent(variantId)}',
      'inventory_adjustment',
      '$companyId:$warehouseId:$variantId:$key',
      data,
      key,
      companyId: companyId,
      warehouseId: warehouseId,
      variantId: variantId,
      verify: verify,
    );
  }

  Future<Map<String, dynamic>> createWarehouse(
    String companyId,
    Map<String, dynamic> data,
  ) async {
    final local = await _local;
    if (_isLocalOnly(local, companyId)) {
      final code = (data['code'] ?? '').toString().trim();
      if (code.isEmpty ||
          local.store
              .list('warehouse')
              .any(
                (row) =>
                    row['company_id']?.toString() == companyId &&
                    row['code']?.toString().toLowerCase() == code.toLowerCase(),
              )) {
        throw StateError(
          code.isEmpty ? 'warehouse_code_required' : 'warehouse_code_exists',
        );
      }
      final id = _localWarehouseId(companyId, data);
      final payload = <String, dynamic>{
        ...data,
        'id': id,
        'company_id': companyId,
        'name_ar': data['name_ar'] ?? data['nameAr'] ?? code,
        'name_en': data['name_en'] ?? data['nameEn'] ?? code,
        'storefront_enabled':
            data['storefront_enabled'] ?? data['storefrontEnabled'] ?? false,
        'is_active': data['is_active'] ?? 1,
        '_scope': companyId,
        'local_only': true,
      };
      local.store.put(type: 'warehouse', id: id, payload: payload);
      return payload;
    }
    return _write(
      '/companies/$companyId/warehouses',
      'warehouse',
      '$companyId:local-${DateTime.now().microsecondsSinceEpoch}',
      data,
      null,
      companyId: companyId,
      warehouseId: 'pending',
    );
  }

  String _localWarehouseId(String companyId, Map<String, dynamic> data) {
    final seed = (data['code'] ?? data['id'] ?? 'warehouse').toString().trim();
    final safeSeed = (seed.isEmpty ? 'warehouse' : seed).replaceAll(
      RegExp(r'[^A-Za-z0-9_.-]+'),
      '-',
    );
    return '$companyId:local-$safeSeed-${DateTime.now().toUtc().microsecondsSinceEpoch}-${Random.secure().nextInt(0x7fffffff).toRadixString(16)}';
  }

  Map<String, dynamic> _storeLocalMovement(
    OfflineRepositorySupport local,
    String companyId,
    String warehouseId,
    Map<String, dynamic> data,
    String key, {
    required String operation,
    String? variantId,
  }) {
    final id = '$companyId:$warehouseId:$operation:$key';
    final payload = <String, dynamic>{
      ...data,
      'id': id,
      'company_id': companyId,
      'warehouse_id': warehouseId,
      'variant_id': ?variantId,
      '_scope': '$companyId:$warehouseId',
      'operation': operation,
      'unposted_local': true,
      'posted': false,
      'local_only': true,
      'local_pending': true,
      'sync_status': 'unposted_local',
      'pending_details': {
        'status': 'unposted_local',
        'local_only': true,
        'posted': false,
        'operation': operation,
        'company_id': companyId,
        'warehouse_id': warehouseId,
        'variant_id': ?variantId,
        'idempotency_key': key,
      },
    };
    local.store.put(type: 'inventory_movement', id: id, payload: payload);
    return payload;
  }

  Future<Map<String, dynamic>> _write(
    String path,
    String type,
    String id,
    Map<String, dynamic> data,
    String? key, {
    required String companyId,
    required String warehouseId,
    String? variantId,
    void Function(Map<String, dynamic>)? verify,
  }) async {
    try {
      final response = await _ref
          .read(dioProvider)
          .post<Map<String, dynamic>>(
            path,
            data: data,
            options: key == null
                ? null
                : Options(
                    headers: {'Idempotency-Key': key},
                    followRedirects: false,
                  ),
          );
      final result = response.data ?? <String, dynamic>{};
      verify?.call(result);
      (await _local).store.put(
        type: type,
        id: id,
        payload: {...result, ...data},
      );
      return result;
    } on DioException catch (e) {
      if (!_offline(e) ||
          e.type == DioExceptionType.cancel ||
          e.type == DioExceptionType.badCertificate) {
        rethrow;
      }
      final pending = {
        ...data,
        'id': id,
        'companyId': companyId,
        'warehouseId': warehouseId,
        'variantId': ?variantId,
        'idempotencyKey': ?key,
        'local_pending': true,
        'requires_online_commit': true,
      };
      return (await _local).pending(
        type: type,
        id: id,
        operation: key == null ? 'create' : type,
        payload: pending,
        operationId: key,
      );
    }
  }
}

final inventoryAdminRepositoryProvider = Provider<InventoryAdminRepository>(
  (ref) => InventoryAdminRepository(ref),
);
final adminWarehousesProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>(
      (ref, companyId) =>
          ref.watch(inventoryAdminRepositoryProvider).warehouses(companyId),
    );
final inventoryValuationProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>(
      (ref, companyId) =>
          ref.watch(inventoryAdminRepositoryProvider).valuation(companyId),
    );
final stockVariantsProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>(
      (ref, companyId) =>
          ref.watch(inventoryAdminRepositoryProvider).stockVariants(companyId),
    );
final inventoryMovementsProvider =
    FutureProvider.family<List<Map<String, dynamic>>, WarehouseInventoryScope>(
      (ref, scope) => ref
          .watch(inventoryAdminRepositoryProvider)
          .movements(scope.companyId, scope.warehouseId),
    );
final inventoryAuditProvider =
    FutureProvider.family<List<Map<String, dynamic>>, WarehouseInventoryScope>(
      (ref, scope) => ref
          .watch(inventoryAdminRepositoryProvider)
          .auditTrail(scope.companyId, scope.warehouseId),
    );

class WarehouseInventoryScope {
  const WarehouseInventoryScope(this.companyId, this.warehouseId);
  final String companyId;
  final String warehouseId;
  @override
  bool operator ==(Object other) =>
      other is WarehouseInventoryScope &&
      other.companyId == companyId &&
      other.warehouseId == warehouseId;
  @override
  int get hashCode => Object.hash(companyId, warehouseId);
}

String newInventoryIdempotencyKey() =>
    'stock-${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(0x7fffffff).toRadixString(16).padLeft(8, '0')}';

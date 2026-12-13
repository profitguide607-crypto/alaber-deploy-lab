import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/offline_repository_support.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'manual_sales_invoice_contract.dart';

class ManualSalesRepository {
  ManualSalesRepository(this._ref);

  final Ref _ref;

  Future<OfflineRepositorySupport> get _local async =>
      OfflineRepositorySupport(await _ref.read(localDatabaseProvider.future));

  bool _offline(DioException error) =>
      error.response == null || (error.response?.statusCode ?? 0) >= 500;

  // R177: وضع «أونلاين فقط» يجعل السيرفر مصدر الحقيقة الوحيد — فشل الشبكة
  // هنا خطأ صريح لا سقوط صامت إلى كاش محلي قد يكون قديماً.
  bool get _requiresRemoteTruth =>
      _ref.read(networkSettingsProvider).mode == NetworkMode.onlineOnly;

  List<Map<String, dynamic>> _rows(Object? value) =>
      (value is List ? value : const [])
          .whereType<Map>()
          .map((row) => row.cast<String, dynamic>())
          .toList(growable: false);

  Future<Map<String, dynamic>> create({
    required String companyId,
    required String warehouseId,
    required String customerId,
    String? customerName,
    required String paymentMethod,
    required List<Map<String, dynamic>> lines,
    required String idempotencyKey,
  }) async {
    final normalizedCompany = companyId.trim();
    final normalizedWarehouse = warehouseId.trim();
    final normalizedCustomer = customerId.trim();
    final key = idempotencyKey.trim();
    if (normalizedCompany.isEmpty ||
        normalizedWarehouse.isEmpty ||
        normalizedCustomer.isEmpty ||
        !const {'cash', 'credit'}.contains(paymentMethod) ||
        key.length < 16 ||
        key.length > 128 ||
        lines.isEmpty ||
        lines.length > 100) {
      throw ArgumentError(
        'A manual invoice needs a valid scope, settlement, key and 1–100 lines',
      );
    }

    final normalizedLines = <Map<String, dynamic>>[];
    final variants = <String>{};
    var totalMinor = 0;
    for (final line in lines) {
      final variantId = line['variantId']?.toString().trim() ?? '';
      final quantity = line['quantity'];
      final unitPriceMinor = line['unitPriceMinor'];
      if (variantId.isEmpty ||
          !variants.add(variantId) ||
          quantity is! int ||
          quantity < 1 ||
          unitPriceMinor is! int ||
          unitPriceMinor < 0) {
        throw ArgumentError(
          'Manual invoice lines need unique variants and valid minor-unit amounts',
        );
      }
      if (unitPriceMinor > 9007199254740991 ~/ quantity) {
        throw ArgumentError(
          'Manual invoice amount exceeds the supported integer range',
        );
      }
      final lineTotal = quantity * unitPriceMinor;
      if (lineTotal > 9007199254740991 ||
          totalMinor > 9007199254740991 - lineTotal) {
        throw ArgumentError(
          'Manual invoice amount exceeds the supported integer range',
        );
      }
      totalMinor += lineTotal;
      normalizedLines.add({
        'variantId': variantId,
        'quantity': quantity,
        'unitPriceMinor': unitPriceMinor,
      });
    }
    if (totalMinor <= 0) {
      throw ArgumentError('Zero-value manual invoices are not supported');
    }

    final payload = <String, dynamic>{
      'companyId': normalizedCompany,
      'warehouseId': normalizedWarehouse,
      'customerId': normalizedCustomer,
      if (customerName != null && customerName.trim().isNotEmpty)
        'customerName': customerName.trim(),
      'paymentMethod': paymentMethod,
      'lines': normalizedLines,
      'idempotencyKey': key,
      'sourceType': 'manual_admin',
      'status': 'awaiting_sync',
      'local_pending': true,
    };
    final local = await _local;
    final localId = '$normalizedCompany:$key';
    local.pending(
      type: 'manual_sales_invoice',
      id: localId,
      operation: 'create',
      payload: payload,
      operationId: key,
    );

    try {
      final response =
          (await _ref
                  .read(dioProvider)
                  .post<Map<String, dynamic>>(
                    '/companies/${Uri.encodeComponent(normalizedCompany)}/manual-invoices',
                    data: {
                      'warehouseId': normalizedWarehouse,
                      'customerId': normalizedCustomer,
                      'paymentMethod': paymentMethod,
                      'lines': normalizedLines,
                    },
                    options: Options(headers: {'Idempotency-Key': key}),
                  ))
              .data ??
          <String, dynamic>{};
      if (!ManualSalesInvoiceContract.isConfirmed(
        response,
        paymentMethod: paymentMethod,
      )) {
        local.database.markSyncResult(
          key,
          status: 'dead_letter',
          error: 'invalid_manual_invoice_response',
        );
        throw StateError('The API did not confirm that the invoice was issued');
      }
      final confirmed = <String, dynamic>{
        ...payload,
        ...response,
        '_company': normalizedCompany,
        'idempotencyKey': key,
        'sourceType': 'manual_admin',
        'local_pending': false,
        'sync_status': 'applied',
      };
      local.database.markSyncResult(key, status: 'applied');
      local.store.put(
        type: 'manual_sales_invoice',
        id: localId,
        payload: confirmed,
      );
      return confirmed;
    } on DioException catch (error) {
      if (!_offline(error)) {
        local.database.markSyncResult(
          key,
          status: 'dead_letter',
          error: error.message ?? 'manual_invoice_rejected',
        );
        rethrow;
      }
      return {
        ...?local.store.get('manual_sales_invoice', localId),
        '_company': normalizedCompany,
        'local_pending': true,
      };
    }
  }

  Future<List<Map<String, dynamic>>> report(
    String companyId, {
    String? query,
    String? customerId,
    String? variantId,
    String? from,
    String? to,
    String? paymentMethod,
    int limit = 200,
  }) async {
    final normalizedCompany = companyId.trim();
    if (normalizedCompany.isEmpty) return const [];
    final parameters = <String, dynamic>{
      if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
      if (customerId != null && customerId.isNotEmpty) 'customerId': customerId,
      if (variantId != null && variantId.isNotEmpty) 'variantId': variantId,
      if (from != null && from.isNotEmpty) 'from': from,
      if (to != null && to.isNotEmpty) 'to': to,
      if (paymentMethod != null && paymentMethod != 'all')
        'paymentMethod': paymentMethod,
      'sourceType': 'manual_admin',
      'limit': limit.clamp(1, 500),
    };
    final local = await _local;
    try {
      final rows =
          ((await _ref
                          .read(dioProvider)
                          .get<List<dynamic>>(
                            '/companies/${Uri.encodeComponent(normalizedCompany)}/invoice-report',
                            queryParameters: parameters,
                          ))
                      .data ??
                  const [])
              .whereType<Map>()
              .map((row) => row.cast<String, dynamic>())
              .toList(growable: false);
      for (final row in rows) {
        local.store.put(
          type: 'manual_sales_report',
          id: '$normalizedCompany:${row['id']}',
          payload: {...row, '_company': normalizedCompany},
        );
      }
      return rows;
    } on DioException catch (error) {
      if (!_offline(error) || _requiresRemoteTruth) rethrow;
      final needle = query?.trim().toLowerCase() ?? '';
      final rows = local.store.list('manual_sales_report').where((row) {
        if (row['_company'] != normalizedCompany) return false;
        if (customerId != null &&
            row['customer_id']?.toString() != customerId) {
          return false;
        }
        if (paymentMethod == 'cash' && row['payment_method'] != 'cash') {
          return false;
        }
        if (paymentMethod == 'credit' && row['payment_method'] != 'credit') {
          return false;
        }
        final issueDate = row['issued_at']?.toString().split('T').first ?? '';
        if (from != null && from.isNotEmpty && issueDate.compareTo(from) < 0) {
          return false;
        }
        if (to != null && to.isNotEmpty && issueDate.compareTo(to) > 0) {
          return false;
        }
        if (variantId != null && variantId.isNotEmpty) {
          final variants =
              row['variant_ids']?.toString().split(',') ?? const [];
          if (!variants.contains(variantId)) return false;
        }
        if (needle.isNotEmpty &&
            ![
              row['invoice_number'],
              row['order_number'],
              row['customer_name'],
            ].any(
              (value) =>
                  value?.toString().toLowerCase().contains(needle) == true,
            )) {
          return false;
        }
        return true;
      }).toList();
      rows.sort((a, b) {
        final dateOrder = (b['issued_at']?.toString() ?? '').compareTo(
          a['issued_at']?.toString() ?? '',
        );
        return dateOrder != 0
            ? dateOrder
            : (b['invoice_number']?.toString() ?? '').compareTo(
                a['invoice_number']?.toString() ?? '',
              );
      });
      return rows.take(limit.clamp(1, 500)).toList(growable: false);
    }
  }

  Future<Map<String, dynamic>> options(String companyId) async {
    final normalizedCompany = companyId.trim();
    if (normalizedCompany.isEmpty) return const {};
    final local = await _local;
    final company = local.store.get('company', normalizedCompany);
    if (company?['local_only'] == true) {
      final actor = await _ref.read(sessionProvider.future);
      if (actor?.isWorkspaceOwner != true ||
          actor?.mustChangePassword != false ||
          actor?.hasPermissionFor(normalizedCompany, 'accounting:write') !=
              true ||
          company?['id'] != normalizedCompany ||
          [false, 0].contains(company?['is_active'])) {
        throw StateError('manual_sales_local_scope_unverified');
      }
      return _localOptions(local, normalizedCompany, company!);
    }
    try {
      final response =
          (await _ref
                  .read(dioProvider)
                  .get<Map<String, dynamic>>(
                    '/companies/${Uri.encodeComponent(normalizedCompany)}/manual-sales/options',
                  ))
              .data ??
          const <String, dynamic>{};
      final result = <String, dynamic>{
        'warehouses': _rows(response['warehouses']),
        'variants': _rows(response['variants']),
        '_company': normalizedCompany,
      };
      // R180: شركة محلية مستعادة (local_only) لا يعرفها السيرفر — فيهودي
      // رد السيرفر الفارغ (200) إلى قوائم فارغة رغم وجود المخازن والأصناف
      // محليًا. حينها القراءة المحلية هي مصدر الحقيقة (نفس بوابات التحقق).
      final liveEmpty =
          (result['warehouses'] as List).isEmpty ||
          (result['variants'] as List).isEmpty;
      if (liveEmpty && company?['local_only'] == true) {
        return _localOptions(local, normalizedCompany, company!);
      }
      local.store.put(
        type: 'manual_sales_options',
        id: normalizedCompany,
        payload: result,
      );
      return result;
    } on DioException catch (error) {
      if (!_offline(error) || _requiresRemoteTruth) rethrow;
      final cached = local.store.get('manual_sales_options', normalizedCompany);
      if (cached == null ||
          ((cached['warehouses'] as List? ?? const []).isEmpty &&
              company?['local_only'] == true)) {
        if (company?['local_only'] == true) {
          return _localOptions(local, normalizedCompany, company!);
        }
        rethrow;
      }
      return cached;
    }
  }

  Map<String, dynamic> _localOptions(
    OfflineRepositorySupport local,
    String companyId,
    Map<String, dynamic> company,
  ) {
    final warehouses = local.store
        .list('warehouse')
        .where(
          (row) =>
              row['company_id'] == companyId &&
              row['id'] is String &&
              (row['id'] as String).isNotEmpty &&
              ![false, 0].contains(row['is_active']),
        )
        .toList();
    final products = local.store
        .list('product')
        .where(
          (row) =>
              row['company_id'] == companyId &&
              (row['status'] == 'active' ||
                  (row['status'] == null && row['published'] == true)) &&
              ![false, 0].contains(row['is_active']),
        );
    final variants = <String, Map<String, dynamic>>{};
    for (final product in products) {
      final nested = _rows(product['variants']);
      for (final variant in nested.isEmpty ? [product] : nested) {
        final id = variant['id'];
        if (id is! String ||
            id.isEmpty ||
            (variant['company_id'] != null &&
                variant['company_id'] != companyId) ||
            ![null, product['id']].contains(variant['product_id']) ||
            [false, 0].contains(variant['is_active'])) {
          continue;
        }
        variants[id] = {
          'variant_id': id,
          'variant_sku': variant['sku'] ?? product['sku'],
          'product_name_ar': product['name_ar'] ?? product['name'],
          'unit_price_minor': variant['price_minor'] ?? variant['priceMinor'],
          'currency': company['functional_currency'] ?? company['currency'],
        };
      }
    }
    return {
      'warehouses': warehouses,
      'variants': variants.values.toList(),
      '_company': companyId,
    };
  }

  Future<List<Map<String, dynamic>>> pendingInvoices(String companyId) async {
    final local = await _local;
    final pending = <Map<String, dynamic>>[];
    for (final row in local.store.list('manual_sales_invoice')) {
      final rowCompany =
          row['_company']?.toString() ??
          row['companyId']?.toString() ??
          row['company_id']?.toString();
      if (rowCompany != companyId || row['local_pending'] != true) continue;
      final operationId = row['idempotencyKey']?.toString();
      final sync = operationId == null
          ? null
          : local.database.syncOperation(operationId);
      pending.add({
        ...row,
        'sync_status': sync?['status']?.toString() ?? 'pending',
        'sync_error': sync?['last_error']?.toString(),
      });
    }
    return pending;
  }

  Future<void> retryPending(String operationId) async {
    final local = await _local;
    local.database.retrySyncOperation(operationId);
  }
}

final manualSalesRepositoryProvider = Provider<ManualSalesRepository>(
  (ref) => ManualSalesRepository(ref),
);

typedef ManualSalesReportFilter = ({
  String companyId,
  String query,
  String customerId,
  String paymentMethod,
  String variantId,
  String from,
  String to,
});

final manualSalesReportProvider =
    FutureProvider.family<List<Map<String, dynamic>>, ManualSalesReportFilter>(
      (ref, filter) => ref
          .watch(manualSalesRepositoryProvider)
          .report(
            filter.companyId,
            query: filter.query,
            customerId: filter.customerId.isEmpty ? null : filter.customerId,
            variantId: filter.variantId.isEmpty ? null : filter.variantId,
            from: filter.from.isEmpty ? null : filter.from,
            to: filter.to.isEmpty ? null : filter.to,
            paymentMethod: filter.paymentMethod,
          ),
    );

final manualSalesOptionsProvider =
    FutureProvider.family<Map<String, dynamic>, String>(
      (ref, companyId) =>
          ref.watch(manualSalesRepositoryProvider).options(companyId),
    );

final manualSalesPendingProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>(
      (ref, companyId) =>
          ref.watch(manualSalesRepositoryProvider).pendingInvoices(companyId),
    );

import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/offline_repository_support.dart';
import '../../core/database/repository_write_scope.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'local_purchasing_projection.dart';

class PurchaseApprovalOfflineException implements Exception {
  const PurchaseApprovalOfflineException();
}

class PurchasingRepository {
  PurchasingRepository(this._ref);
  final Ref _ref;
  Future<OfflineRepositorySupport> get _local async =>
      OfflineRepositorySupport(await _ref.read(localDatabaseProvider.future));
  bool _offline(DioException e) =>
      e.response == null || (e.response?.statusCode ?? 0) >= 500;

  // R177: وضع «أونلاين فقط» يمنع القراءة من الكاش المحلي عند فشل السيرفر.
  bool get _requiresRemoteTruth =>
      _ref.read(networkSettingsProvider).mode == NetworkMode.onlineOnly;
  List<Map<String, dynamic>> _rows(Object? x) => (x is List ? x : const [])
      .whereType<Map>()
      .map((e) => e.cast<String, dynamic>())
      .toList();
  Future<List<Map<String, dynamic>>> partners(String c) async {
    final projection = LocalPurchasingProjection((await _local).store, c);
    if (projection.isLocal) return projection.partners();
    try {
      final r = _rows(
        (await _ref
                .read(dioProvider)
                .get<List<dynamic>>('/marketplace/companies/$c/partners'))
            .data,
      ).where((x) => x['partner_type'] == 'supplier').toList();
      final l = await _local;
      for (final x in r) {
        l.store.put(
          type: 'supplier_partner',
          id: '$c:${x['id']}',
          payload: {...x, '_company': c},
        );
      }
      return r;
    } on DioException catch (e) {
      if (!_offline(e) || _requiresRemoteTruth) rethrow;
      return (await _local).store
          .list('supplier_partner')
          .where((x) => x['_company'] == c)
          .toList();
    }
  }

  Future<List<Map<String, dynamic>>> orders(String c) async {
    final projection = LocalPurchasingProjection((await _local).store, c);
    if (projection.isLocal) return projection.orders();
    try {
      final r = _rows(
        (await _ref
                .read(dioProvider)
                .get<List<dynamic>>('/purchasing/companies/$c/purchase-orders'))
            .data,
      );
      final l = await _local;
      for (final x in r) {
        l.store.put(
          type: 'purchase_order',
          id: '$c:${x['id']}',
          payload: {...x, '_company': c},
        );
      }
      return r;
    } on DioException catch (e) {
      if (!_offline(e) || _requiresRemoteTruth) rethrow;
      return (await _local).store
          .list('purchase_order')
          .where((x) => x['_company'] == c)
          .toList();
    }
  }

  /// Read the existing server PDF only. No cache writes, offline queue, or
  /// synthetic fallback: local-only purchase invoices need their own adapter.
  Future<Uint8List> invoicePdf(String c, String id) {
    final actor = _ref.read(sessionProvider).asData?.value;
    final network = _ref.read(networkSettingsProvider);
    bool allowed() =>
        actor != null &&
        actor.isActive &&
        !actor.isGuest &&
        !actor.mustChangePassword &&
        identical(actor, _ref.read(sessionProvider).asData?.value) &&
        identical(network, _ref.read(networkSettingsProvider)) &&
        _ref.read(selectedCompanyProvider) == c &&
        (actor.hasPermissionFor(c, 'purchasing:write') ||
            actor.hasPermissionFor(c, 'marketplace:approve'));
    if (!allowed() || c.trim().isEmpty || id.trim().isEmpty) {
      throw StateError('purchase_document_access_denied');
    }
    return runRepositoryWork(_ref, () async {
      final local = await _local;
      if (!allowed() || LocalPurchasingProjection(local.store, c).isLocal) {
        throw StateError('purchase_document_server_required');
      }
      final response = await _ref
          .read(dioProvider)
          .get<List<int>>(
            '/purchasing/companies/${Uri.encodeComponent(c)}/purchase-orders/${Uri.encodeComponent(id)}/print.pdf',
            options: Options(responseType: ResponseType.bytes),
          );
      final bytes = response.data;
      if (bytes == null ||
          bytes.length < 5 ||
          String.fromCharCodes(bytes.take(5)) != '%PDF-') {
        throw const FormatException('purchase_document_pdf_required');
      }
      return Uint8List.fromList(bytes);
    }, isAllowed: allowed);
  }

  Future<Map<String, dynamic>> detail(String c, String id) async {
    final projection = LocalPurchasingProjection((await _local).store, c);
    if (projection.isLocal) return projection.detail(id);
    try {
      final r =
          (await _ref
                  .read(dioProvider)
                  .get<Map<String, dynamic>>(
                    '/purchasing/companies/$c/purchase-orders/$id',
                  ))
              .data ??
          {};
      (await _local).store.put(
        type: 'purchase_order',
        id: '$c:$id',
        payload: {...r, '_company': c},
      );
      return r;
    } on DioException catch (e) {
      if (!_offline(e) || _requiresRemoteTruth) rethrow;
      return (await _local).store.get('purchase_order', '$c:$id') ?? {};
    }
  }

  Future<Map<String, dynamic>> create({
    required String companyId,
    required String supplierPartnerId,
    required String currency,
    required String idempotencyKey,
    required List<Map<String, dynamic>> lines,
  }) => _post(companyId, '', {
    'supplierPartnerId': supplierPartnerId,
    'currency': currency,
    'idempotencyKey': idempotencyKey,
    'lines': lines,
  }, idempotencyKey);
  Future<Map<String, dynamic>> manualInvoice({
    required String companyId,
    required String supplierPartnerId,
    required String currency,
    required String idempotencyKey,
    required List<Map<String, dynamic>> lines,
  }) async {
    final payload = {
      'supplierPartnerId': supplierPartnerId,
      'currency': currency,
      'idempotencyKey': idempotencyKey,
      'lines': lines,
    };
    try {
      return (await _ref
                  .read(dioProvider)
                  .post<Map<String, dynamic>>(
                    '/purchasing/companies/$companyId/purchase-orders/manual-invoices',
                    data: payload,
                    options: Options(
                      headers: {'Idempotency-Key': idempotencyKey},
                    ),
                  ))
              .data ??
          {};
    } on DioException catch (e) {
      if (!_offline(e) || _requiresRemoteTruth) rethrow;
      final local = await _local;
      final localId = 'local-$idempotencyKey';
      local.store.put(
        type: 'purchase_order',
        id: '$companyId:$localId',
        payload: {
          'id': localId,
          'order_number': localId,
          'status': 'pending_sync',
          'supplier_name': supplierPartnerId,
          ...payload,
          '_company': companyId,
          'local_pending': true,
        },
      );
      return local.pending(
        type: 'purchase_operation',
        id: '$companyId:$idempotencyKey',
        operation: 'manual-invoice',
        payload: {
          ...payload,
          'companyId': companyId,
          'path': 'manual-invoices',
          'local_pending': true,
        },
        operationId: idempotencyKey,
      );
    }
  }

  Future<Map<String, dynamic>> transition({
    required String companyId,
    required String orderId,
    required String action,
  }) => _post(
    companyId,
    '$orderId/$action',
    const {},
    null,
    queueOffline: action != 'approve',
  );
  Future<Map<String, dynamic>> receive({
    required String companyId,
    required String orderId,
    required Map<String, dynamic> body,
  }) {
    final key = 'purchase-receive-${DateTime.now().microsecondsSinceEpoch}';
    return _post(companyId, '$orderId/receive', {
      ...body,
      'idempotencyKey': key,
    }, key);
  }

  Future<Map<String, dynamic>> returnGoods({
    required String companyId,
    required String orderId,
    required Map<String, dynamic> body,
  }) {
    final key = 'purchase-return-${DateTime.now().microsecondsSinceEpoch}';
    return _post(companyId, '$orderId/return', {
      ...body,
      'idempotencyKey': key,
    }, key);
  }

  Future<Map<String, dynamic>> pay({
    required String companyId,
    required String orderId,
    required Map<String, dynamic> body,
  }) {
    final key = 'purchase-pay-${DateTime.now().microsecondsSinceEpoch}';
    return _post(companyId, '$orderId/pay', {
      ...body,
      'idempotencyKey': key,
    }, key);
  }

  Future<Map<String, dynamic>> statement({
    required String companyId,
    required String supplierId,
    String? from,
    String? to,
    String? currency,
  }) async {
    final projection = LocalPurchasingProjection(
      (await _local).store,
      companyId,
    );
    if (projection.isLocal) {
      return projection.statement(
        supplierId,
        from: from,
        to: to,
        currency: currency,
      );
    }
    final q = <String, dynamic>{
      if (from?.isNotEmpty == true) 'from': from,
      if (to?.isNotEmpty == true) 'to': to,
      if (currency?.isNotEmpty == true) 'currency': currency,
    };
    final key = '$companyId:$supplierId:${q.toString()}';
    try {
      final r =
          (await _ref
                  .read(dioProvider)
                  .get<Map<String, dynamic>>(
                    '/purchasing/companies/$companyId/purchase-orders/suppliers/$supplierId/statement',
                    queryParameters: q,
                  ))
              .data ??
          {};
      (await _local).store.put(type: 'supplier_statement', id: key, payload: r);
      return r;
    } on DioException catch (e) {
      if (!_offline(e) || _requiresRemoteTruth) rethrow;
      return (await _local).store.get('supplier_statement', key) ?? {};
    }
  }

  Future<Map<String, dynamic>> _post(
    String c,
    String suffix,
    Map<String, dynamic> data,
    String? key, {
    bool queueOffline = true,
  }) async {
    final id = key ?? '${DateTime.now().microsecondsSinceEpoch}';
    try {
      return (await _ref
                  .read(dioProvider)
                  .post<Map<String, dynamic>>(
                    '/purchasing/companies/$c/purchase-orders${suffix.isEmpty ? '' : '/$suffix'}',
                    data: data,
                    options: key == null
                        ? null
                        : Options(headers: {'Idempotency-Key': key}),
                  ))
              .data ??
          {};
    } on DioException catch (e) {
      if (!_offline(e) || _requiresRemoteTruth) rethrow;
      if (!queueOffline) throw const PurchaseApprovalOfflineException();
      final local = await _local;
      if (suffix.isEmpty) {
        final localId = 'local-$id';
        local.store.put(
          type: 'purchase_order',
          id: '$c:$localId',
          payload: {
            'id': localId,
            'order_number': localId,
            'status': 'pending_sync',
            'supplier_name': data['supplierPartnerId']?.toString() ?? '',
            ...data,
            '_company': c,
            'local_pending': true,
          },
        );
      }
      return local.pending(
        type: 'purchase_operation',
        id: '$c:$id',
        operation: suffix.isEmpty ? 'create-purchase' : suffix,
        payload: {
          ...data,
          'companyId': c,
          'path': suffix,
          'local_pending': true,
        },
        operationId: key,
      );
    }
  }
}

final purchasingRepositoryProvider = Provider<PurchasingRepository>(
  (ref) => PurchasingRepository(ref),
);
final purchasingPartnersProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>(
      (ref, c) => ref.read(purchasingRepositoryProvider).partners(c),
    );
final purchaseOrdersProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>(
      (ref, c) => ref.read(purchasingRepositoryProvider).orders(c),
    );
final purchaseOrderDetailProvider =
    FutureProvider.family<Map<String, dynamic>, String>((ref, key) {
      final parts = key.split(':');
      return ref
          .read(purchasingRepositoryProvider)
          .detail(parts.first, parts.skip(1).join(':'));
    });

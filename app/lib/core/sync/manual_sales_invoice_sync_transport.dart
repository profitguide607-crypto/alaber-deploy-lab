import 'dart:convert';

import 'package:dio/dio.dart';

import '../../features/accounting/manual_sales_invoice_contract.dart';
import 'sync_models.dart';

class ManualSalesInvoiceSyncTransport {
  ManualSalesInvoiceSyncTransport(this._dio);

  final Dio _dio;

  Future<SyncPushResult> push(LocalSyncOperation operation) async {
    try {
      if (operation.operation != 'create') {
        return const SyncPushResult.failed(
          'unsupported_manual_invoice_operation',
          failureClass: SyncFailureClass.permanent,
        );
      }
      final payload = (jsonDecode(operation.payloadJson) as Map)
          .cast<String, dynamic>();
      if (_isLocalOnly(payload)) {
        return const SyncPushResult.failed(
          'local_only_manual_invoice_not_posted',
          failureClass: SyncFailureClass.permanent,
        );
      }
      final companyId = _optionalString(payload, const [
        'companyId',
        'company_id',
      ]);
      final warehouseId = _optionalString(payload, const [
        'warehouseId',
        'warehouse_id',
      ]);
      final customerId = _optionalString(payload, const [
        'customerId',
        'customer_id',
      ]);
      final paymentMethod = _optionalString(payload, const [
        'paymentMethod',
        'payment_method',
      ]);
      final idempotencyKey =
          _optionalString(payload, const [
            'idempotencyKey',
            'idempotency_key',
          ]) ??
          operation.id;
      final rawLines = payload['lines'];
      if (companyId == null ||
          warehouseId == null ||
          customerId == null ||
          paymentMethod == null ||
          !const ['cash', 'credit'].contains(paymentMethod) ||
          rawLines is! List ||
          rawLines.isEmpty ||
          rawLines.length > 100 ||
          idempotencyKey.length < 16 ||
          idempotencyKey.length > 128) {
        return const SyncPushResult.failed(
          'invalid_manual_invoice_payload',
          failureClass: SyncFailureClass.permanent,
        );
      }

      final lines = <Map<String, dynamic>>[];
      final variantIds = <String>{};
      var totalMinor = 0;
      for (final rawLine in rawLines) {
        if (rawLine is! Map) {
          return const SyncPushResult.failed(
            'invalid_manual_invoice_line',
            failureClass: SyncFailureClass.permanent,
          );
        }
        final line = rawLine.cast<String, dynamic>();
        final variantId = _optionalString(line, const [
          'variantId',
          'variant_id',
        ]);
        final quantity = _positiveInt(line['quantity']);
        final unitPriceMinor =
            line['unitPriceMinor'] ?? line['unit_price_minor'];
        if (variantId == null ||
            !variantIds.add(variantId) ||
            quantity == null ||
            unitPriceMinor is! int ||
            unitPriceMinor < 0 ||
            unitPriceMinor > 9007199254740991 ~/ quantity) {
          return const SyncPushResult.failed(
            'invalid_manual_invoice_line',
            failureClass: SyncFailureClass.permanent,
          );
        }
        final lineTotal = quantity * unitPriceMinor;
        if (totalMinor > 9007199254740991 - lineTotal) {
          return const SyncPushResult.failed(
            'manual_invoice_amount_overflow',
            failureClass: SyncFailureClass.permanent,
          );
        }
        totalMinor += lineTotal;
        lines.add({
          'variantId': variantId,
          'quantity': quantity,
          'unitPriceMinor': unitPriceMinor,
        });
      }
      if (totalMinor <= 0) {
        return const SyncPushResult.failed(
          'zero_value_manual_invoice_not_supported',
          failureClass: SyncFailureClass.permanent,
        );
      }

      final response = await _dio.post<Map<String, dynamic>>(
        '/companies/${Uri.encodeComponent(companyId)}/manual-invoices',
        data: {
          'warehouseId': warehouseId,
          'customerId': customerId,
          'paymentMethod': paymentMethod,
          'lines': lines,
        },
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      );
      final result = _map(response.data);
      if (!ManualSalesInvoiceContract.isConfirmed(
        result,
        paymentMethod: paymentMethod,
      )) {
        return const SyncPushResult.failed(
          'invalid_manual_invoice_response',
          failureClass: SyncFailureClass.permanent,
        );
      }
      return SyncPushResult.applied(
        remote: SyncRemoteEntity(
          entityType: operation.entityType,
          entityId: operation.entityId,
          version: operation.version,
          payload: {
            ...payload,
            ...result!,
            '_company': companyId,
            'idempotencyKey': idempotencyKey,
            'sourceType': 'manual_admin',
            'local_pending': false,
            'sync_status': SyncOperationStatus.applied,
          },
        ),
      );
    } on DioException catch (error) {
      return SyncPushResult.failed(
        _message(error),
        failureClass: _failureClass(error),
      );
    } on FormatException catch (error) {
      return SyncPushResult.failed(
        error.message,
        failureClass: SyncFailureClass.permanent,
      );
    } on TypeError catch (error) {
      return SyncPushResult.failed(
        error.toString(),
        failureClass: SyncFailureClass.permanent,
      );
    }
  }

  bool _isLocalOnly(Map<String, dynamic> payload) =>
      _truthy(payload['local_only']) ||
      _truthy(payload['localOnly']) ||
      _truthy(payload['unposted_local']) ||
      _truthy(payload['unpostedLocal']);

  bool _truthy(Object? value) =>
      value == true || value == 1 || value?.toString().toLowerCase() == 'true';

  String? _optionalString(Map<String, dynamic> payload, List<String> keys) {
    for (final key in keys) {
      final value = payload[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return null;
  }

  int? _positiveInt(Object? value) => value is int && value > 0 ? value : null;

  Map<String, dynamic>? _map(Object? value) =>
      value is Map ? value.cast<String, dynamic>() : null;

  String _message(DioException error) {
    final body = error.response?.data;
    if (body is Map && body['message'] is String) {
      return body['message'] as String;
    }
    return error.message ?? 'manual_invoice_request_failed';
  }

  String _failureClass(DioException error) {
    final status = error.response?.statusCode;
    if (status == 401 || status == 403) return SyncFailureClass.auth;
    if (status != null && status >= 400 && status < 500) {
      return SyncFailureClass.permanent;
    }
    return SyncFailureClass.transient;
  }
}

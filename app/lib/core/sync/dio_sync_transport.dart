import 'commerce_sync_transport.dart';
import 'guest_link_sync_transport.dart';
import 'guest_link_protocol.dart';
import '../session/guest_authority_binding.dart';
import 'address_sync_transport.dart';

import 'dart:convert';

import 'package:dio/dio.dart';

import 'manual_sales_invoice_sync_transport.dart';
import 'sync_engine.dart';
import 'sync_models.dart';
import 'catalog_image_uploader.dart';

part 'dio_sync_transport_validation.dart';

class DioSyncTransport implements SyncTransport {
  DioSyncTransport(
    this._dio, {
    this._uploadImage,
    this._currentActorId,
    this._commerceScopeAllowed,
    this.currentGuestPrincipal,
    this.currentAuthority,
    this.guestBinding,
  });
  final String? Function()? _currentActorId;
  final bool Function(String, String)? _commerceScopeAllowed;
  final CatalogImageUploader? _uploadImage;
  final String? Function()? currentGuestPrincipal, currentAuthority;
  final Future<GuestAuthorityBinding?> Function(GuestBindingScope)?
  guestBinding;

  final Dio _dio;

  @override
  Future<SyncPushResult> push({
    required String deviceId,
    required LocalSyncOperation operation,
  }) async {
    if (operation.entityType == 'assistant_message') {
      return const SyncPushResult.failed(
        'assistant_message_explicit_send_required',
        failureClass: SyncFailureClass.permanent,
      );
    }
    if (operation.entityType == GuestLinkProtocol.entity) {
      return GuestLinkSyncTransport(
        _dio,
        actor: _currentActorId,
        principal: currentGuestPrincipal,
        authority: currentAuthority,
        scopeAllowed: _commerceScopeAllowed,
        binding: guestBinding,
      ).push(operation);
    }
    if (operation.entityType == 'cart_line') {
      return await CommerceSyncTransport(
        _dio,
        _currentActorId,
        _commerceScopeAllowed,
      ).push(operation);
    }
    if (operation.entityType == 'order') {
      try {
        final p = jsonDecode(operation.payloadJson) as Map;
        if (!const [
          'order_status',
          'shipment_status',
          'customer_receipt',
        ].contains(p['sync_action'])) {
          return await CommerceSyncTransport(
            _dio,
            _currentActorId,
            _commerceScopeAllowed,
          ).push(operation);
        }
      } on FormatException {
        return const SyncPushResult.failed(
          'invalid_order_envelope',
          failureClass: SyncFailureClass.permanent,
        );
      }
    }
    if (operation.entityType == 'address') {
      return AddressSyncTransport(_dio, _currentActorId).push(operation);
    }
    if (operation.entityType == 'manual_sales_invoice') {
      return ManualSalesInvoiceSyncTransport(_dio).push(operation);
    }
    if (operation.entityType == 'inventory_receipt' ||
        operation.entityType == 'inventory_adjustment') {
      return _pushInventoryDomain(operation);
    }
    try {
      final payload = await _preparePayload(operation);
      final response = await _dio.post<Map<String, dynamic>>(
        '/sync/push',
        data: {
          'deviceId': deviceId,
          'operations': [
            {
              'operationId': operation.id,
              'entityType': operation.entityType,
              'entityId': operation.entityId,
              'operation': operation.operation,
              'payload': payload,
              'requestHash': operation.requestHash,
              'version': operation.version,
            },
          ],
        },
      );
      final body = response.data ?? const <String, dynamic>{};
      final conflicts = _list(body['conflicts']);
      if (conflicts.isNotEmpty) {
        if (conflicts.length != 1 || _list(body['accepted']).isNotEmpty) {
          throw const FormatException('sync_conflict_acknowledgement_invalid');
        }
        final event = conflicts.single;
        if (event['operationId'] != operation.id ||
            event['entityType'] != operation.entityType ||
            event['entityId'] != operation.entityId ||
            event['status'] != 'conflict') {
          throw const FormatException('sync_conflict_acknowledgement_mismatch');
        }
        final raw = _map(event['remote']);
        final remote = raw == null
            ? SyncRemoteEntity(
                entityType: operation.entityType,
                entityId: operation.entityId,
                version: 0,
                payload: const {
                  'remote_exists': false,
                  'review_required': true,
                },
              )
            : _remote(raw);
        if (remote.entityType != operation.entityType ||
            remote.entityId != operation.entityId) {
          throw const FormatException('sync_conflict_entity_mismatch');
        }
        return SyncPushResult.conflicted(remote: remote, conflict: remote);
      }
      final accepted = _list(body['accepted']);
      if (accepted.length != 1) {
        throw const FormatException('sync_acknowledgement_count_invalid');
      }
      final event = accepted.single;
      if (event['operationId'] != operation.id ||
          event['status'] != 'accepted' ||
          event['applied'] != true ||
          event['entityType'] != operation.entityType ||
          event['entityId'] != operation.entityId ||
          event['version'] is! int ||
          event['version'] != operation.version) {
        throw const FormatException(
          'sync_acknowledgement_scope_or_version_mismatch',
        );
      }
      final result = _map(event['result']);
      if (result == null) {
        throw const FormatException('sync_acknowledgement_result_missing');
      }
      return SyncPushResult.applied(
        remote: SyncRemoteEntity(
          entityType: _string(event['entityType'], operation.entityType),
          entityId: _string(event['entityId'], operation.entityId),
          version: _int(event['version']),
          payload: result,
          deleted: operation.operation == 'delete',
        ),
      );
    } on DioException catch (error) {
      return SyncPushResult.failed(
        _message(error),
        failureClass: _failureClass(error),
      );
    } on FormatException {
      // The server may have committed. Hold the same operation for review;
      // never auto-create a second command or accept a malformed response.
      final remote = SyncRemoteEntity(
        entityType: operation.entityType,
        entityId: operation.entityId,
        version: operation.version,
        payload: const {
          'review_required': true,
          'reason': 'invalid_sync_acknowledgement',
        },
      );
      return SyncPushResult.conflicted(remote: remote, conflict: remote);
    }
  }

  Future<SyncPushResult> _pushInventoryDomain(
    LocalSyncOperation operation,
  ) async {
    try {
      final payload = (jsonDecode(operation.payloadJson) as Map)
          .cast<String, dynamic>();
      if (_isLocalOnly(payload)) {
        return const SyncPushResult.failed(
          'local_only_inventory_not_posted',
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
      final idempotencyKey =
          _optionalString(payload, const [
            'idempotencyKey',
            'idempotency_key',
          ]) ??
          operation.id;
      if (companyId == null || warehouseId == null) {
        return const SyncPushResult.failed(
          'invalid_inventory_scope',
          failureClass: SyncFailureClass.permanent,
        );
      }
      if (idempotencyKey.length < 16 || idempotencyKey.length > 128) {
        return const SyncPushResult.failed(
          'invalid_inventory_idempotency_key',
          failureClass: SyncFailureClass.permanent,
        );
      }

      late final String path;
      late final Map<String, dynamic> data;
      if (operation.entityType == 'inventory_receipt') {
        if (_optionalString(payload, const [
              'purchaseOrderId',
              'purchase_order_id',
            ]) !=
            null) {
          return const SyncPushResult.failed(
            'inventory_purchase_order_receipt_not_supported_by_official_endpoint',
            failureClass: SyncFailureClass.permanent,
          );
        }
        final receipt = _receiptPayload(payload);
        if (receipt == null) {
          return const SyncPushResult.failed(
            'invalid_inventory_receipt_payload',
            failureClass: SyncFailureClass.permanent,
          );
        }
        path =
            '/companies/${Uri.encodeComponent(companyId)}/warehouses/${Uri.encodeComponent(warehouseId)}/inventory/receipts';
        data = receipt;
      } else {
        final adjustment = _adjustmentPayload(payload);
        if (adjustment == null) {
          return const SyncPushResult.failed(
            'invalid_inventory_adjustment_payload',
            failureClass: SyncFailureClass.permanent,
          );
        }
        final variantId = adjustment.remove('variantId')! as String;
        path =
            '/companies/${Uri.encodeComponent(companyId)}/warehouses/${Uri.encodeComponent(warehouseId)}/inventory/adjustments/${Uri.encodeComponent(variantId)}';
        data = adjustment;
      }

      final response = await _dio.post<Map<String, dynamic>>(
        path,
        data: data,
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      );
      final result = _map(response.data);
      if (result == null || result.isEmpty) {
        return const SyncPushResult.failed('empty_inventory_response');
      }
      return SyncPushResult.applied(
        // The domain endpoint does not issue a sync version. The response is
        // authoritative for this outbox row and is force-reconciled by the
        // engine using the row's local version.
        remote: SyncRemoteEntity(
          entityType: operation.entityType,
          entityId: operation.entityId,
          version: operation.version,
          payload: result,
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
    }
  }

  Map<String, dynamic>? _receiptPayload(Map<String, dynamic> payload) {
    final type = _optionalString(payload, const ['type']);
    final reference = _optionalString(payload, const ['reference']);
    final rawLines = payload['lines'];
    if (type == null ||
        !const ['opening', 'purchase'].contains(type) ||
        reference == null ||
        rawLines is! List ||
        rawLines.isEmpty) {
      return null;
    }
    final lines = <Map<String, dynamic>>[];
    for (final raw in rawLines) {
      if (raw is! Map) return null;
      final line = raw.cast<String, dynamic>();
      final variantId = _optionalString(line, const [
        'variantId',
        'variant_id',
      ]);
      final quantity = _positiveInt(line['quantity']);
      if (variantId == null || quantity == null) return null;
      final rawCost = line['unitCostMinor'] ?? line['unit_cost_minor'];
      final unitCostMinor = _optionalPositiveInt(rawCost);
      if (rawCost != null && unitCostMinor == null) return null;
      lines.add({
        'variantId': variantId,
        'quantity': quantity,
        'unitCostMinor': ?unitCostMinor,
      });
    }
    return {'type': type, 'reference': reference, 'lines': lines};
  }

  Map<String, dynamic>? _adjustmentPayload(Map<String, dynamic> payload) {
    final direction = _optionalString(payload, const ['direction']);
    final reference = _optionalString(payload, const ['reference']);
    final variantId = _optionalString(payload, const [
      'variantId',
      'variant_id',
    ]);
    final quantity = _positiveInt(payload['quantity']);
    if (direction == null ||
        !const ['increase', 'decrease'].contains(direction) ||
        reference == null ||
        variantId == null ||
        quantity == null) {
      return null;
    }
    final rawCost = payload['unitCostMinor'] ?? payload['unit_cost_minor'];
    final unitCostMinor = _optionalPositiveInt(rawCost);
    if (rawCost != null && unitCostMinor == null) return null;
    return {
      'direction': direction,
      'reference': reference,
      'quantity': quantity,
      'variantId': variantId,
      'unitCostMinor': ?unitCostMinor,
    };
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

  int? _optionalPositiveInt(Object? value) =>
      value == null ? null : _positiveInt(value);

  Future<Map<String, dynamic>> _preparePayload(
    LocalSyncOperation operation,
  ) async {
    final payload = (jsonDecode(operation.payloadJson) as Map)
        .cast<String, dynamic>();
    final url = payload['url']?.toString() ?? '';
    if (operation.entityType != 'admin_image' ||
        operation.operation != 'create' ||
        !url.startsWith('data:image/')) {
      return payload;
    }
    final companyId = (payload['companyId'] ?? payload['company_id'])
        ?.toString();
    final productId = (payload['productId'] ?? payload['product_id'])
        ?.toString();
    if (companyId == null ||
        companyId.isEmpty ||
        productId == null ||
        productId.isEmpty) {
      throw const FormatException('invalid_catalogue_upload_scope');
    }
    final uploader = _uploadImage;
    if (uploader == null) {
      throw const FormatException('guarded_catalogue_uploader_required');
    }
    final mimeType = payload['mimeType']?.toString() ?? 'image/jpeg';
    // Enforce a bound before allocating the decoded data URI.
    if (url.length > 6 * 1024 * 1024) {
      throw const FormatException('catalogue_image_payload_too_large');
    }
    final bytes = base64Decode(url.split(',').last);
    final uploaded = await uploader(
      companyId,
      productId,
      payload['fileName']?.toString() ?? 'offline-image.jpg',
      mimeType,
      bytes,
    );
    return {
      ...payload,
      'companyId': companyId,
      'productId': productId,
      ...uploaded,
    };
  }

  @override
  Future<SyncPullResult> pull({
    required String deviceId,
    required String? cursor,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/sync/pull',
      queryParameters: {'deviceId': deviceId, 'cursor': ?cursor},
    );
    final body = response.data ?? const <String, dynamic>{};
    final next = body['cursor'];
    if (next is! String ||
        !RegExp(r'^\d{1,16}$').hasMatch(next) ||
        BigInt.parse(next) > BigInt.from(9007199254740991) ||
        (cursor != null &&
            RegExp(r'^\d+$').hasMatch(cursor) &&
            BigInt.parse(next) < BigInt.parse(cursor))) {
      throw const FormatException('sync_pull_cursor_invalid');
    }
    final entities = _list(body['entities'])
        .map(_remote)
        .toList(growable: false);
    return SyncPullResult(nextCursor: next, entities: entities);
  }

  String _message(DioException error) {
    final body = error.response?.data;
    if (body is Map && body['message'] is String) {
      return body['message'] as String;
    }
    return error.message ?? 'sync_request_failed';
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

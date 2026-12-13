import '../networking/api_client.dart';

import 'dart:convert';

import 'package:dio/dio.dart';

import 'commerce_outbox_protocol.dart';
import 'sync_models.dart';

class CommerceSyncTransport {
  CommerceSyncTransport(this.dio, this.actor, this.scopeAllowed);
  final Dio dio;
  final String? Function()? actor;
  final bool Function(String, String)? scopeAllowed;
  SyncPushResult review(LocalSyncOperation op, String reason) {
    final remote = SyncRemoteEntity(
      entityType: op.entityType,
      entityId: op.entityId,
      version: op.version,
      payload: {'review_required': true, 'reason': reason},
    );
    return SyncPushResult.conflicted(remote: remote, conflict: remote);
  }

  Future<SyncPushResult> push(LocalSyncOperation op) async {
    try {
      final payload = Map<String, dynamic>.from(
        jsonDecode(op.payloadJson) as Map,
      );
      final raw = payload['_commerce_command'];
      if (raw is! Map) {
        return review(op, 'legacy_commerce_delivery_requires_review');
      }
      final c = Map<String, dynamic>.from(raw);
      final owner = actor?.call();
      final company = c['companyId'];
      final warehouse = c['warehouseId'];
      if (owner == null ||
          c['actorId'] != owner ||
          payload['owner_account_id'] != owner ||
          company is! String ||
          warehouse is! String ||
          scopeAllowed?.call(company, warehouse) != true ||
          op.requestHash != CommerceOutboxProtocol.fingerprint(c)) {
        return review(op, 'commerce_identity_or_fingerprint_requires_review');
      }
      late final Response<dynamic> response;
      if (c['protocol'] == CommerceOutboxProtocol.cart &&
          op.entityType == 'cart_line') {
        if (!CommerceOutboxProtocol.revision(c['expectedRevision'])) {
          return review(op, 'cart_revision_required');
        }
        final headers = {
          'Idempotency-Key': op.id,
          'X-Cart-Protocol': CommerceOutboxProtocol.cart,
          'X-Cart-Owner': owner,
          'X-Cart-Hash': op.requestHash,
          'X-Cart-Company': company,
          'X-Cart-Warehouse': warehouse,
          'If-Match': c['expectedRevision'],
        };
        final options = Options(
          headers: headers,
          followRedirects: false,
          maxRedirects: 0,
        );
        if (c['action'] == 'set') {
          response = await dio.put(
            '/cart/items',
            data: {
              'variantId': c['variantId'],
              'quantity': c['quantity'],
              'companyId': company,
              'warehouseId': warehouse,
            },
            options: options,
          );
        } else if (c['action'] == 'delete') {
          response = await dio.delete(
            '/cart/items/${Uri.encodeComponent(c['variantId'] as String)}',
            options: options,
          );
        } else {
          return review(op, 'cart_action_invalid');
        }
        if (actor?.call() != owner ||
            scopeAllowed?.call(company, warehouse) != true) {
          return review(op, 'commerce_context_changed_after_send');
        }
        final body = Map<String, dynamic>.from(response.data as Map);
        if (body['owner_user_id'] != owner ||
            body['company_id'] != company ||
            body['warehouse_id'] != warehouse ||
            !CommerceOutboxProtocol.revision(body['revision']) ||
            body['rows'] is! List) {
          return review(op, 'cart_acknowledgement_requires_review');
        }
        final rows = (body['rows'] as List)
            .map((r) => Map<String, dynamic>.from(r as Map))
            .toList();
        final ids = <String>{};
        for (final row in rows) {
          if (row['company_id'] != company ||
              row['warehouse_id'] != warehouse ||
              row['variant_id'] is! String ||
              !ids.add(row['variant_id']) ||
              row['quantity'] is! int ||
              row['quantity'] < 1) {
            return review(op, 'cart_acknowledgement_scope_mismatch');
          }
        }
        final selected = rows
            .where((r) => r['variant_id'] == c['variantId'])
            .toList();
        if (c['action'] == 'set'
            ? (selected.length != 1 ||
                  selected.single['quantity'] != c['quantity'])
            : selected.isNotEmpty) {
          return review(op, 'cart_acknowledgement_content_mismatch');
        }
        return SyncPushResult.applied(
          remote: SyncRemoteEntity(
            entityType: op.entityType,
            entityId: op.entityId,
            version: op.version,
            deleted: c['action'] == 'delete',
            payload: {
              ...payload,
              if (selected.isNotEmpty) ...selected.single,
              'local_pending': false,
              '_commerce_ack_revision': body['revision'],
            },
          ),
        );
      }
      if (c['protocol'] != CommerceOutboxProtocol.checkout ||
          op.entityType != 'order' ||
          payload['sync_action'] != 'checkout') {
        return review(op, 'commerce_protocol_invalid');
      }
      final wire = Map<String, dynamic>.from(c['request'] as Map);
      if (wire['delivery'] is Map &&
          c['apiDestination'] != normalizeApiBaseUrl(dio.options.baseUrl)) {
        return review(op, 'checkout_destination_changed_review_required');
      }
      if (wire['companyId'] != company ||
          wire['warehouseId'] != warehouse ||
          !CommerceOutboxProtocol.revision(wire['cartRevision'])) {
        return review(op, 'checkout_snapshot_invalid');
      }
      response = await dio.post(
        '/orders',
        data: wire,
        options: Options(
          headers: {'Idempotency-Key': op.id, 'X-Commerce-Owner': owner},
          followRedirects: false,
          maxRedirects: 0,
        ),
      );
      if (actor?.call() != owner ||
          scopeAllowed?.call(company, warehouse) != true) {
        return review(op, 'commerce_context_changed_after_send');
      }
      final result = Map<String, dynamic>.from(response.data as Map);
      if (result['id'] is! String || result['company_id'] != company) {
        return review(op, 'checkout_acknowledgement_requires_review');
      }
      if (c['reviewedTotals'] is Map) {
        final totals = c['reviewedTotals'] as Map;
        if (result['total_minor'] != totals['totalMinor'] ||
            result['currency'] != totals['currency']) {
          return review(op, 'checkout_total_acknowledgement_requires_review');
        }
      }
      if (wire['delivery'] is Map) {
        final d = result['delivery'];
        if (d is! Map ||
            d['method_id'] != (wire['delivery'] as Map)['id'] ||
            d['method_revision'] != (wire['delivery'] as Map)['revision'] ||
            d['quote_hash'] != wire['reviewedQuoteHash'] ||
            d['fee_minor'] != (c['reviewedTotals'] as Map?)?['feeMinor']) {
          return review(op, 'delivery_acknowledgement_requires_review');
        }
      }
      return SyncPushResult.applied(
        remote: SyncRemoteEntity(
          entityType: op.entityType,
          entityId: op.entityId,
          version: op.version,
          payload: {
            ...result,
            'owner_account_id': owner,
            'local_pending': false,
          },
        ),
      );
    } on DioException catch (error) {
      final code = error.response?.statusCode;
      if (code == 409 ||
          code == 404 ||
          error.type == DioExceptionType.cancel ||
          error.type == DioExceptionType.badCertificate) {
        return review(op, 'commerce_remote_state_requires_review');
      }
      return SyncPushResult.failed(
        'commerce_send_not_confirmed',
        failureClass: code == 401 || code == 403
            ? SyncFailureClass.auth
            : code != null && code >= 400 && code < 500
            ? SyncFailureClass.permanent
            : SyncFailureClass.transient,
      );
    } on FormatException {
      return review(op, 'commerce_envelope_invalid');
    } on TypeError {
      return review(op, 'commerce_envelope_invalid');
    }
  }
}

import 'dart:convert';

import 'package:dio/dio.dart';

import '../networking/api_client.dart';
import '../session/guest_authority_binding.dart';
import 'guest_link_protocol.dart';
import 'sync_models.dart';

/// Domain adapter for the existing SyncEngine/operation evidence/retry queue.
/// Replays the SAME POST after an uncertain result; never re-previews a consumed
/// bearer, rotates it, or changes the frozen user consent/scope/revisions.
class GuestLinkSyncTransport {
  GuestLinkSyncTransport(
    this.dio, {
    required this.actor,
    required this.principal,
    required this.authority,
    required this.scopeAllowed,
    required this.binding,
  });
  final Dio dio;
  final String? Function()? actor, principal, authority;
  final bool Function(String, String)? scopeAllowed;
  final Future<GuestAuthorityBinding?> Function(GuestBindingScope)? binding;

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
      final c = GuestLinkProtocol.command(op.payloadJson);
      final scope = GuestLinkProtocol.scope(c);
      bool current() =>
          actor?.call() == c['actorId'] &&
          principal?.call() == scope.principalId &&
          normalizeApiBaseUrl(authority?.call() ?? '') == scope.authority &&
          scopeAllowed?.call(scope.companyId, scope.warehouseId) == true;
      if (op.entityType != GuestLinkProtocol.entity ||
          op.operation != 'upsert' ||
          op.entityId !=
              GuestLinkProtocol.entityId(scope, c['serverGuestId'] as String) ||
          !RegExp(r'^[A-Za-z0-9][A-Za-z0-9._:-]{15,127}$').hasMatch(op.id) ||
          op.requestHash != GuestLinkProtocol.fingerprint(c) ||
          !current()) {
        return review(op, 'guest_link_context_or_fingerprint_requires_review');
      }
      final proof = await binding?.call(scope);
      if (!current()) return review(op, 'guest_link_context_changed');
      if (proof == null ||
          proof.scope.storageScope != scope.storageScope ||
          proof.serverGuestId != c['serverGuestId']) {
        return review(op, 'guest_link_original_proof_required');
      }
      // Negotiate the actor-bound contract before an irreversible write. Older
      // backends strip unknown DTO fields, so a matching ack is not enough.
      final capability = (await dio.get<Map<String, dynamic>>(
        '/guest/link/capabilities',
        options: Options(
          followRedirects: false,
          maxRedirects: 0,
          extra: {'credentialAuthority': scope.authority},
        ),
      )).data;
      if (!current() ||
          capability == null ||
          capability['protocol'] != GuestLinkProtocol.protocol ||
          capability['owner_contract'] != 'guest-link-owner-v1' ||
          capability['owner_user_id'] != c['actorId'] ||
          capability['expectedOwnerUserIdRequired'] != true ||
          capability['durable_receipt_replay'] != true ||
          capability['grants_permissions'] != false ||
          capability['phone_ownership_verified'] != false) {
        return review(op, 'guest_link_owner_contract_requires_review');
      }
      // Expiry is decided by the server: committed receipts remain replayable
      // with the original proof even after the guest bearer is consumed/expired.
      final response = await dio.post<Map<String, dynamic>>(
        '/guest/link',
        data: {
          'companyId': scope.companyId,
          'warehouseId': scope.warehouseId,
          'confirmed': true,
          'expectedOwnerUserId': c['actorId'],
          'expectedCartRevision': c['expectedCartRevision'],
          'expectedGuestRevision': c['expectedGuestRevision'],
        },
        options: Options(
          followRedirects: false,
          maxRedirects: 0,
          extra: {'credentialAuthority': scope.authority},
          headers: {'x-guest-session': proof.token, 'Idempotency-Key': op.id},
        ),
      );
      if (!current()) {
        return review(op, 'guest_link_context_changed_after_send');
      }
      final result = response.data;
      if (result == null ||
          result['protocol'] != GuestLinkProtocol.protocol ||
          result['linked'] != true ||
          result['owner_user_id'] != c['actorId'] ||
          result['guest_session_id'] != proof.serverGuestId ||
          result['company_id'] != scope.companyId ||
          result['warehouse_id'] != scope.warehouseId ||
          result['operation_id'] != op.id ||
          result['phone_ownership_verified'] != false ||
          result['grants_permissions'] != false ||
          result['adopted_cart_lines'] != c['expectedCartLines'] ||
          result['linked_order_count'] != c['expectedOrderCount'] ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch('${result['cartRevision']}')) {
        return review(op, 'guest_link_acknowledgement_requires_review');
      }
      final original = Map<String, dynamic>.from(
        jsonDecode(op.payloadJson) as Map,
      );
      return SyncPushResult.applied(
        remote: SyncRemoteEntity(
          entityType: op.entityType,
          entityId: op.entityId,
          version: op.version,
          payload: {
            ...original,
            'local_pending': false,
            'server_linked': true,
            'acknowledged_operation_id': op.id,
            'adopted_cart_lines': result['adopted_cart_lines'],
            'linked_order_count': result['linked_order_count'],
            'phone_ownership_verified': false,
            'grants_permissions': false,
          },
        ),
      );
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      if (code == 409 ||
          code == 404 ||
          e.type == DioExceptionType.cancel ||
          e.type == DioExceptionType.badCertificate ||
          (code != null && code >= 300 && code < 400)) {
        return review(op, 'guest_link_remote_state_requires_review');
      }
      return SyncPushResult.failed(
        'guest_link_send_not_confirmed',
        failureClass: code == 401 || code == 403
            ? SyncFailureClass.auth
            : code != null && code >= 400 && code < 500
            ? SyncFailureClass.permanent
            : SyncFailureClass.transient,
      );
    } on FormatException {
      return review(op, 'guest_link_envelope_requires_review');
    } on TypeError {
      return review(op, 'guest_link_envelope_requires_review');
    } on StateError {
      return review(op, 'guest_link_context_requires_review');
    } catch (_) {
      // Storage/plugin errors may contain credential material. Do not let the
      // generic engine persist their raw message in last_error/conflict data.
      return review(op, 'guest_link_private_transport_unavailable');
    }
  }
}

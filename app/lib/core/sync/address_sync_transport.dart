import 'dart:convert';

import 'package:dio/dio.dart';

import 'address_outbox_protocol.dart';
import 'sync_models.dart';

/// Only SyncEngine invokes this sender. The repository never sends address writes.
class AddressSyncTransport {
  AddressSyncTransport(this.dio, this.currentActorId);
  final Dio dio;
  final String? Function()? currentActorId;

  SyncPushResult _review(LocalSyncOperation op, String reason) {
    final remote = SyncRemoteEntity(
      entityType: 'address',
      entityId: op.entityId,
      version: op.version,
      payload: {'review_required': true, 'reason': reason},
    );
    return SyncPushResult.conflicted(remote: remote, conflict: remote);
  }

  Future<SyncPushResult> push(LocalSyncOperation op) async {
    final actor = currentActorId?.call();
    try {
      final payload = jsonDecode(op.payloadJson) as Map;
      final raw = payload['_address_command'];
      if (raw is! Map || raw['protocol'] != AddressOutboxProtocol.name) {
        return _review(op, 'legacy_address_delivery_requires_review');
      }
      final command = Map<String, dynamic>.from(raw);
      if (actor == null ||
          actor.isEmpty ||
          command['actorId'] != actor ||
          payload['owner_account_id'] != actor) {
        return _review(op, 'address_actor_review_required');
      }
      final action = command['action'];
      final id = command['id'];
      if (!AddressOutboxProtocol.validId(id) ||
          payload['id'] != id ||
          !RegExp(r'^addr-op-[a-f0-9]{40}$').hasMatch(op.id) ||
          op.requestHash != command['requestHash'] ||
          op.requestHash != AddressOutboxProtocol.fingerprint(command) ||
          !const ['create', 'update', 'delete'].contains(action) ||
          op.operation != action ||
          (action != 'create' &&
              !AddressOutboxProtocol.validRevision(
                command['expectedRevision'],
              ))) {
        return _review(op, 'address_envelope_requires_review');
      }
      final options = Options(
        followRedirects: false,
        maxRedirects: 0,
        headers: {
          'Idempotency-Key': op.id,
          'X-Address-Protocol': AddressOutboxProtocol.name,
          'X-Address-Id': id,
          'X-Address-Owner': actor,
          'X-Address-Hash': op.requestHash,
          'If-Match': ?command['expectedRevision'],
        },
      );
      late final Response<Map<String, dynamic>> response;
      if (action == 'create') {
        response = await dio.post<Map<String, dynamic>>(
          '/addresses',
          data: command['fields'],
          options: options,
        );
      } else if (action == 'update') {
        response = await dio.patch<Map<String, dynamic>>(
          '/addresses/${Uri.encodeComponent(id as String)}',
          data: command['fields'],
          options: options,
        );
      } else {
        response = await dio.delete<Map<String, dynamic>>(
          '/addresses/${Uri.encodeComponent(id as String)}',
          options: options,
        );
      }
      if (currentActorId?.call() != actor) {
        return _review(op, 'address_actor_changed_after_send');
      }
      final result = response.data;
      if (result == null ||
          result['id'] != id ||
          result['user_id'] != actor ||
          (action == 'delete'
              ? result['deleted'] != true
              : !AddressOutboxProtocol.validRevision(result['revision']))) {
        // Do not auto replay after an ambiguous successful response.
        return _review(op, 'address_acknowledgement_requires_review');
      }
      return SyncPushResult.applied(
        remote: SyncRemoteEntity(
          entityType: 'address',
          entityId: op.entityId,
          version: op.version,
          payload: {
            ...result,
            'owner_account_id': actor,
            'local_pending': false,
          },
          deleted: action == 'delete',
        ),
      );
    } on DioException catch (error) {
      final code = error.response?.statusCode;
      if (code == 409 ||
          code == 404 ||
          error.type == DioExceptionType.cancel ||
          error.type == DioExceptionType.badCertificate) {
        return _review(op, 'address_remote_state_requires_review');
      }
      return SyncPushResult.failed(
        'address_send_not_confirmed',
        failureClass: code == 401 || code == 403
            ? SyncFailureClass.auth
            : code != null && code >= 400 && code < 500
            ? SyncFailureClass.permanent
            : SyncFailureClass.transient,
      );
    } on FormatException {
      return _review(op, 'address_invalid_envelope');
    } on TypeError {
      return _review(op, 'address_invalid_envelope');
    }
  }
}

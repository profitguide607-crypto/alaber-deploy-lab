import '../../core/networking/command_decision.dart';
import '../../core/database/command_decision_store.dart';

import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/database/repository_write_scope.dart';
import '../../core/networking/api_client.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../../core/sync/address_outbox_protocol.dart';
import '../auth/auth_repository.dart';
import '../accounting/local_sales_accounting.dart';
import '../cart/commerce_repository.dart';

part 'aftercare_decision_review.dart';

final aftercareSettlementRepositoryProvider = Provider(
  AftercareSettlementRepository.new,
);
final aftercareSummaryProvider =
    FutureProvider.family<
      Map<String, dynamic>,
      ({String company, String order})
    >((ref, key) {
      ref.watch(sessionProvider);
      ref.watch(localDatabaseProvider);
      ref.watch(selectedCompanyProvider);
      ref.watch(networkSettingsProvider);
      return ref
          .watch(aftercareSettlementRepositoryProvider)
          .summary(key.company, key.order);
    });

class AftercareSettlementRepository {
  AftercareSettlementRepository(this.ref);
  final Ref ref;
  SessionUser? _actor() {
    final user = ref.read(sessionProvider).asData?.value;
    final db = ref.read(localDatabaseProvider).asData?.value;
    if (user == null ||
        db == null ||
        user.isGuest ||
        !user.isActive ||
        user.mustChangePassword) {
      return null;
    }
    if (!user.isLocalOnly) return user;
    final row = LocalEntityStore(db).get('session_user', user.id);
    if (row == null) return null;
    final fresh = SessionUser.fromJson(row);
    return fresh.isActive && !fresh.mustChangePassword ? fresh : null;
  }

  bool allowed(String company, List<String> permissions) {
    try {
      final user = _actor();
      return user != null &&
          ref.read(selectedCompanyProvider) == company &&
          permissions.every((p) => user.hasPermissionFor(company, p));
    } catch (_) {
      return false;
    }
  }

  Future<T> _work<T>(
    String company,
    List<String> permissions,
    Future<T> Function() action,
  ) => runRepositoryWork(
    ref,
    action,
    isAllowed: () => allowed(company, permissions),
  );
  bool local(LocalEntityStore store, String company) {
    final row = store.get('company', company);
    return row?['local_only'] == true || row?['local_only'] == 1;
  }

  String _path(String company, String order) =>
      '/companies/${Uri.encodeComponent(company)}/orders/${Uri.encodeComponent(order)}/aftercare';
  Future<Map<String, dynamic>> summary(String company, String order) =>
      _work(company, ['orders:write', 'accounting:read'], () async {
        final store = LocalEntityStore(
          await ref.read(localDatabaseProvider.future),
        );
        if (local(store, company)) {
          return LocalSalesAccounting(store)
              .localAftercareSummary(company, order);
        }
        final row =
            (await ref
                    .read(dioProvider)
                    .get<Map<String, dynamic>>(_path(company, order)))
                .data;
        if (row == null ||
            row['companyId'] != company ||
            row['orderId'] != order) {
          throw const FormatException('aftercare_summary_scope_mismatch');
        }
        return row;
      });
  List<Map<String, dynamic>> pending(String company, String order) {
    if (!allowed(company, ['orders:write', 'accounting:read'])) return [];
    final db = ref.read(localDatabaseProvider).asData?.value;
    final actor = _actor()?.id;
    return db == null
        ? []
        : LocalEntityStore(db)
              .list('aftercare_intent')
              .where(
                (r) =>
                    r['company_id'] == company &&
                    r['order_id'] == order &&
                    r['actor_id'] == actor &&
                    r['status'] == 'awaiting_ack',
              )
              .toList();
  }

  List<String> _permissions(String action, Map<String, dynamic> input) =>
      action == 'mark-failed'
      ? ['orders:write', 'accounting:read']
      : action == 'failed-delivery'
      ? [
          'orders:write',
          'accounting:read',
          'accounting:write',
          'inventory:write',
        ]
      : [
          'orders:write',
          'accounting:read',
          'payments:write',
          if (input['kind'] == 'not_sent') 'companies:manage',
        ];
  Future<Map<String, dynamic>> command(
    String company,
    String order,
    String action,
    Map<String, dynamic> input,
  ) => _work(company, _permissions(action, input), () async {
    if (!RegExp(
      r'^(failed-delivery|mark-failed|refunds|refunds/[A-Za-z0-9._:-]+/events)$',
    ).hasMatch(action)) {
      throw StateError('aftercare_action_invalid');
    }
    final store = LocalEntityStore(
      await ref.read(localDatabaseProvider.future),
    );
    final actor = _actor()!;
    final intent = {
      'id': AddressOutboxProtocol.newId('aftercare'),
      'company_id': company,
      'order_id': order,
      'actor_id': actor.id,
      'action': action,
      'request': jsonDecode(jsonEncode(input)),
      'local': local(store, company),
      'api_destination': local(store, company)
          ? 'local-only'
          : requireValidApiBaseUrl(ref.read(dioProvider).options.baseUrl),
      'status': 'awaiting_ack',
    };
    store.database.transaction(() {
      if (store
          .list('aftercare_intent')
          .any(
            (r) =>
                r['company_id'] == company &&
                r['order_id'] == order &&
                r['status'] == 'awaiting_ack',
          )) {
        throw StateError('aftercare_pending_review');
      }
      store.put(
        type: 'aftercare_intent',
        id: intent['id'] as String,
        payload: intent,
      );
    });
    return _execute(store, intent);
  });
  Future<Map<String, dynamic>> retry(
    String company,
    String order,
    String id,
  ) async {
    final rows = pending(company, order).where((r) => r['id'] == id).toList();
    if (rows.length != 1) throw StateError('aftercare_pending_changed');
    final intent = rows.single;
    final input = Map<String, dynamic>.from(intent['request'] as Map);
    return _work(
      company,
      _permissions(intent['action'] as String, input),
      () async => _execute(
        LocalEntityStore(await ref.read(localDatabaseProvider.future)),
        intent,
      ),
    );
  }

  Future<Map<String, dynamic>> _execute(
    LocalEntityStore store,
    Map<String, dynamic> intent,
  ) async {
    final company = intent['company_id'] as String,
        order = intent['order_id'] as String,
        action = intent['action'] as String,
        key = intent['id'] as String;
    final input = Map<String, dynamic>.from(intent['request'] as Map);
    final user = _actor();
    if (user == null ||
        user.id != intent['actor_id'] ||
        !allowed(company, _permissions(action, input)) ||
        !identical(
          ref.read(localDatabaseProvider).asData?.value,
          store.database,
        ) ||
        intent['local'] != local(store, company)) {
      throw StateError('aftercare_context_changed');
    }
    Map<String, dynamic> result;
    if (intent['local'] == true) {
      store = _AftercareWriteStore(store.database);
      final accounting = LocalSalesAccounting(store);
      result = store.database.transaction(() {
        Map<String, dynamic> out;
        if (action == 'mark-failed') {
          out = accounting.markDeliveryFailed(
            company: company,
            orderId: order,
            reason: input['reason'],
            actor: user.id,
          );
        } else if (action == 'failed-delivery') {
          out = accounting.closeFailedDelivery(
            company: company,
            orderId: order,
            operationId: key,
            reason: input['reason'],
            stockReturned: input['stockReturned'] == true,
            expectedPaid: input['expectedPaidMinor'],
            actor: user.id,
          );
        } else if (action == 'refunds') {
          out = accounting.reserveRefund(
            company: company,
            orderId: order,
            key: key,
            input: input,
            actor: user.id,
          );
        } else {
          out = accounting.refundEvent(
            company: company,
            orderId: order,
            requestId: action.split('/')[1],
            key: key,
            input: input,
            actor: user.id,
          );
        }
        final normalized = {...out, 'companyId': company, 'orderId': order};
        store.put(
          type: 'aftercare_intent',
          id: key,
          payload: {...intent, 'status': 'acknowledged', 'result': normalized},
        );
        return normalized;
      });
    } else {
      if (action == 'mark-failed' ||
          !ref.read(networkSettingsProvider).allowsNetwork ||
          store.database.requiresRestoreReview ||
          intent['api_destination'] !=
              requireValidApiBaseUrl(ref.read(dioProvider).options.baseUrl)) {
        throw StateError('aftercare_network_quarantined');
      }
      final response =
          (await ref
                  .read(dioProvider)
                  .post<Map<String, dynamic>>(
                    '${_path(company, order)}/$action',
                    data: input,
                    options: Options(
                      headers: {'Idempotency-Key': key},
                      followRedirects: false,
                      maxRedirects: 0,
                    ),
                  ))
              .data;
      if (response == null ||
          response['companyId'] != company ||
          response['orderId'] != order) {
        throw const FormatException('aftercare_ack_mismatch');
      }
      result = response;
      if (intent['api_destination'] !=
          requireValidApiBaseUrl(ref.read(dioProvider).options.baseUrl)) {
        throw StateError('command_destination_changed_during_ack');
      }
      persistCommandAcknowledgement(
        store,
        type: 'aftercare_intent',
        intent: intent,
        result: result,
      );
    }
    ref.invalidate(aftercareSummaryProvider);
    ref.invalidate(ordersProvider);
    ref.invalidate(orderDetailProvider(order));
    return result;
  }
}

/// Critical financial writes may not silently skip a row protected by an outbox.
/// Uses the existing entity store and the caller's transaction, never a second DB.
class _AftercareWriteStore extends LocalEntityStore {
  const _AftercareWriteStore(super.database);
  @override
  void put({
    required String type,
    required String id,
    required Object payload,
    String? scope,
    int version = 1,
    bool deleted = false,
    int? updatedAtMs,
  }) {
    final entity = scope == null ? id : LocalEntityStore.scopedId(scope, id);
    if (database.hasOutstandingSyncOperation(type, entity)) {
      throw StateError('aftercare_dirty_row_requires_review');
    }
    super.put(
      type: type,
      id: id,
      payload: payload,
      scope: scope,
      version: version,
      deleted: deleted,
      updatedAtMs: updatedAtMs,
    );
    final saved = database.entityRecord(type, entity);
    if (saved == null ||
        saved['payload_json'] != jsonEncode(payload) ||
        saved['deleted'] != (deleted ? 1 : 0)) {
      throw StateError('aftercare_write_not_persisted');
    }
  }
}

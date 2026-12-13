import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/database/repository_write_scope.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../auth/auth_repository.dart';
import 'customer_return_policy.dart';

final customerReturnRepositoryProvider = Provider(CustomerReturnRepository.new);
final customerReturnRequestsProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>((ref, id) async {
      ref.watch(sessionProvider);
      ref.watch(selectedCompanyProvider);
      ref.watch(localDatabaseProvider);
      return ref.read(customerReturnRepositoryProvider).list(id);
    });
final customerReturnSubmitProvider = Provider(
  (ref) =>
      (String id, String reason) =>
          ref.read(customerReturnRepositoryProvider).submit(id, reason),
);
final returnReviewSubmitProvider = Provider(
  (ref) =>
      (Map<String, dynamic> row, String state, String note, String? document) =>
          ref
              .read(customerReturnRepositoryProvider)
              .review(row, state, note, document),
);

class CustomerReturnRepository {
  CustomerReturnRepository(this.ref);
  final Ref ref;
  Future<(LocalEntityStore, String, SessionUser)> _scope() async {
    final user = ref.read(sessionProvider).asData?.value,
        company = ref.read(selectedCompanyProvider);
    if (user == null ||
        company == null ||
        !user.isActive ||
        user.mustChangePassword) {
      throw StateError('permission_denied');
    }
    final db = await ref.read(localDatabaseProvider.future);
    if (!ref.mounted ||
        !identical(ref.read(sessionProvider).asData?.value, user) ||
        ref.read(selectedCompanyProvider) != company ||
        !identical(ref.read(localDatabaseProvider).asData?.value, db) ||
        db.isClosed ||
        db.isMaintenanceActive) {
      throw StateError('return_context_changed');
    }
    final store = LocalEntityStore(db);
    if (user.isLocalOnly && !user.isGuest) {
      final row = store.get('session_user', user.id);
      if (row == null ||
          jsonEncode(SessionUser.fromJson(row).toJson()) !=
              jsonEncode(user.toJson())) {
        throw StateError('permission_denied');
      }
    }
    return (store, company, user);
  }

  bool _local(LocalEntityStore store, String c) =>
      store.get('company', c)?['local_only'] == true ||
      store.get('company', c)?['local_only'] == 1;
  void _staff(SessionUser user, String c) {
    if (user.isGuest ||
        !user.hasPermissionFor(c, 'orders:read:any') ||
        !user.hasPermissionFor(c, 'orders:write') ||
        !user.hasPermissionFor(c, 'screen:order-management')) {
      throw StateError('permission_denied');
    }
  }

  bool _current(LocalEntityStore s, String c, SessionUser u) =>
      ref.mounted &&
      identical(ref.read(localDatabaseProvider).asData?.value, s.database) &&
      identical(ref.read(sessionProvider).asData?.value, u) &&
      ref.read(selectedCompanyProvider) == c &&
      (!u.isLocalOnly ||
          u.isGuest ||
          jsonEncode(
                SessionUser.fromJson(s.get('session_user', u.id) ?? {})
                    .toJson(),
              ) ==
              jsonEncode(u.toJson()));
  Future<List<Map<String, dynamic>>> list(String id) async {
    final (s, c, u) = await _scope();
    if (!_local(s, c)) {
      if (u.isGuest) {
        throw StateError('verified_commerce_guest_transport_required');
      }
      final data =
          (await ref
                  .read(dioProvider)
                  .get<List<dynamic>>(
                    '/orders/${Uri.encodeComponent(id)}/return-requests',
                  ))
              .data ??
          [];
      if (!_current(s, c, u)) return [];
      return data
          .whereType<Map>()
          .map((r) => r.cast<String, dynamic>())
          .where((r) => r['company_id'] == c && r['order_id'] == id)
          .toList();
    }
    final staff =
        !u.isGuest &&
        u.hasPermissionFor(c, 'orders:read:any') &&
        u.hasPermissionFor(c, 'screen:order-management');
    final result = s
        .listScoped('customer_return_request', c)
        .where(
          (r) =>
              r['company_id'] == c &&
              r['order_id'] == id &&
              (r['owner_account_id'] == u.id || staff),
        );
    return result.map((r) {
      final decisions =
          s
              .listScoped('customer_return_decision', c)
              .where((d) => d['request_id'] == r['id'])
              .toList()
            ..sort(
              (a, b) => (b['revision'] as int).compareTo(a['revision'] as int),
            );
      final last = decisions.firstOrNull;
      return {
        ...r,
        'state': last?['state'] ?? r['state'],
        'revision': last?['revision'] ?? 0,
        'decision_note': last?['note'],
        'sales_return_id': last?['sales_return_id'],
      };
    }).toList();
  }

  Future<void> submit(String id, String reason) async {
    final text = reason.trim();
    if (text.length < 3 ||
        text.length > 500 ||
        RegExp(r'[\x00-\x08\x0b-\x1f\u202a-\u202e\u2066-\u2069]')
            .hasMatch(text)) {
      throw StateError('return_request_invalid');
    }
    final (s, c, u) = await _scope();
    if (!u.hasPermissionFor(c, 'orders:read') ||
        !u.hasPermissionFor(c, 'screen:orders')) {
      throw StateError('permission_denied');
    }
    if (!_local(s, c)) {
      if (u.isGuest) {
        throw StateError('verified_commerce_guest_transport_required');
      }
      await ref
          .read(dioProvider)
          .post<Map<String, dynamic>>(
            '/orders/${Uri.encodeComponent(id)}/return-requests',
            data: {'reason': text},
          );
      if (!_current(s, c, u)) throw StateError('return_context_changed');
    } else {
      await runRepositoryWork(ref, () async {
        if (!_current(s, c, u)) throw StateError('return_context_changed');
        final orders = s
            .list('order')
            .where(
              (o) =>
                  o['id'] == id &&
                  o['company_id'] == c &&
                  o['owner_account_id'] == u.id,
            )
            .toList();
        if (orders.length != 1 ||
            orders.single['status'] != 'delivered' ||
            orders.single['customer_received_at'] == null) {
          throw StateError('customer_receipt_required');
        }
        final requestId = '${u.id}:$id',
            prior = s.getScoped('customer_return_request', c, requestId);
        if (prior != null) {
          if (prior['reason'] != text) {
            throw StateError('return_request_retry_conflict');
          }
          return;
        }
        final snapshot = orders.single['customer_return_policy'];
        final window = customerReturnWindow(
          snapshot is Map ? snapshot.cast<String, dynamic>() : null,
          DateTime.now().toUtc(),
        );
        if (!window.allowed) throw StateError('return_request_window_closed');
        s.database.transaction(() {
          final now = DateTime.now().toUtc().toIso8601String();
          final row = {
            'id': requestId,
            'company_id': c,
            'order_id': id,
            'owner_account_id': u.id,
            'reason': text,
            'state': 'pending_review',
            'manual_policy_review': window.manualReview,
            'created_at': now,
          };
          s.put(
            type: 'customer_return_request',
            scope: c,
            id: requestId,
            payload: row,
          );
          s.put(
            type: 'audit_event',
            scope: c,
            id: 'customer-return:$requestId',
            payload: {
              ...row,
              'action': 'customer.return.requested',
              'actor_id': u.id,
            },
          );
        });
      }, isAllowed: () => _current(s, c, u));
    }
    ref.invalidate(customerReturnRequestsProvider(id));
  }

  Future<void> review(
    Map<String, dynamic> row,
    String state,
    String note,
    String? document,
  ) async {
    final (s, c, u) = await _scope();
    _staff(u, c);
    final message = note.trim();
    if (row['company_id'] != c ||
        !['reviewing', 'rejected', 'fulfilled'].contains(state) ||
        message.length < 3 ||
        message.length > 500 ||
        RegExp(r'[\x00-\x08\x0b-\x1f\u202a-\u202e\u2066-\u2069]')
            .hasMatch(message) ||
        ((state == 'fulfilled') != (document != null && document.isNotEmpty))) {
      throw StateError('return_review_invalid');
    }
    if (!_local(s, c)) {
      await ref
          .read(dioProvider)
          .post<Map<String, dynamic>>(
            '/companies/${Uri.encodeComponent(c)}/return-requests/${Uri.encodeComponent('${row['id']}')}/review',
            data: {
              'state': state,
              'note': message,
              'expectedRevision': row['revision'] ?? 0,
              'salesReturnId': ?document,
            },
          );
      if (!_current(s, c, u)) throw StateError('return_context_changed');
    } else {
      await runRepositoryWork(ref, () async {
        if (!_current(s, c, u)) throw StateError('return_context_changed');
        final canonical = s.getScoped(
          'customer_return_request',
          c,
          '${row['id']}',
        );
        if (canonical == null ||
            canonical['company_id'] != c ||
            canonical['order_id'] != row['order_id']) {
          throw StateError('return_request_missing');
        }
        final decisions =
            s
                .listScoped('customer_return_decision', c)
                .where((d) => d['request_id'] == row['id'])
                .toList()
              ..sort(
                (a, b) =>
                    (b['revision'] as int).compareTo(a['revision'] as int),
              );
        final last = decisions.firstOrNull;
        if (last?['state'] == state &&
            last?['note'] == message &&
            last?['sales_return_id'] == document) {
          return;
        }
        if (['fulfilled', 'rejected'].contains(last?['state']) ||
            (last?['revision'] ?? 0) != (row['revision'] ?? 0)) {
          throw StateError('return_review_changed');
        }
        if (document != null) {
          final doc = s.get('sales_return', document);
          if (doc == null ||
              doc['company_id'] != c ||
              doc['order_id'] != canonical['order_id'] ||
              doc['status'] != 'posted') {
            throw StateError('return_document_not_received');
          }
        }
        s.database.transaction(() {
          final revision = (row['revision'] as int? ?? 0) + 1;
          final value = {
            'request_id': row['id'],
            'order_id': row['order_id'],
            'company_id': c,
            'revision': revision,
            'state': state,
            'note': message,
            'sales_return_id': document,
            'actor_id': u.id,
            'created_at': DateTime.now().toUtc().toIso8601String(),
          };
          s.put(
            type: 'customer_return_decision',
            scope: c,
            id: '${row['id']}:$revision',
            payload: value,
          );
          s.put(
            type: 'audit_event',
            scope: c,
            id: 'return-review:${row['id']}:$revision',
            payload: {...value, 'action': 'customer.return.reviewed'},
          );
        });
      }, isAllowed: () => _current(s, c, u));
    }
    ref.invalidate(customerReturnRequestsProvider('${row['order_id']}'));
  }
}

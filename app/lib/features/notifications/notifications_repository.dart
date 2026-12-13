import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/database/repository_write_scope.dart';
import '../../core/session/session_providers.dart';
import '../auth/auth_repository.dart';
import 'notification_model.dart';
export 'notification_model.dart';

class NotificationsRepository {
  NotificationsRepository(this._ref);
  final Ref _ref;
  bool get _isLocal =>
      _ref.read(sessionProvider).asData?.value?.isLocalOnly == true;
  Future<T> _scoped<T>(Future<T> Function() work) =>
      runRepositoryWork(_ref, work);

  SessionUser _actor(String company) {
    final user = _ref.read(sessionProvider).asData?.value;
    if (company.isEmpty ||
        user == null ||
        !user.isActive ||
        user.isGuest ||
        (!user.isWorkspaceOwner && !user.companyRoles.containsKey(company))) {
      throw StateError('permission_denied');
    }
    return user;
  }

  String _scope(String company, String actor) =>
      jsonEncode(['notifications', company, actor]);
  bool _visible(String company, String actor, Map<String, dynamic> row) =>
      (row['company_id'] ?? row['companyId'] ?? row['_company']) == company &&
      (row['recipient_user_id'] ??
              row['recipientUserId'] ??
              row['recipient_id']) ==
          actor;
  bool _offline(DioException error) =>
      error.type != DioExceptionType.cancel &&
      (error.response == null || (error.response?.statusCode ?? 0) >= 500);
  String _path(String company) =>
      '/companies/${Uri.encodeComponent(company)}/notifications';

  Future<List<AppNotification>> _localList(
    String company,
    String? status,
  ) async {
    final actor = _actor(company).id;
    final db = await _ref.read(localDatabaseProvider.future);
    final store = LocalEntityStore(db);
    final rows = <String, AppNotification>{};
    // Prefer new account/company-scoped records. Legacy rows without a verified
    // recipient are hidden, never reassigned to whoever logs in next or deleted.
    for (final row in [
      ...store.listScoped('notification', _scope(company, actor)),
      ...store.list('notification'),
    ]) {
      if (!_visible(company, actor, row)) continue;
      final n = AppNotification.fromJson(row);
      if (n.id.isNotEmpty) rows.putIfAbsent(n.id, () => n);
    }
    return rows.values
        .where((n) => status == null || n.status == status)
        .toList();
  }

  AppNotification _serverRow(
    String company,
    String actor,
    Map<String, dynamic> row,
  ) {
    final actualCompany = row['company_id'] ?? row['companyId'];
    final recipient =
        row['recipient_user_id'] ??
        row['recipientUserId'] ??
        row['recipient_id'];
    if ((actualCompany != null && actualCompany != company) ||
        (recipient != null && recipient != actor) ||
        '${row['id'] ?? ''}'.isEmpty) {
      throw const FormatException('notification_scope_mismatch');
    }
    // list() on the existing server filters by authenticated recipient but omits
    // that column in its SELECT. Bind only this validated response to this actor.
    return AppNotification.fromJson({
      ...row,
      'company_id': company,
      'recipient_user_id': actor,
    });
  }

  Future<void> _persist(
    String company,
    String actor,
    List<AppNotification> rows,
  ) async {
    _actor(company);
    final db = await _ref.read(localDatabaseProvider.future);
    final store = LocalEntityStore(db);
    db.transaction(() {
      for (final n in rows) {
        store.put(
          type: 'notification',
          id: n.id,
          scope: _scope(company, actor),
          payload: n.toJson(),
        );
      }
    });
  }

  Future<List<AppNotification>> list(String companyId, {String? status}) =>
      _scoped(() async {
        final actor = _actor(companyId).id;
        if (status != null &&
            !const {'unread', 'read', 'resolved', 'expired'}.contains(status)) {
          throw ArgumentError.value(status, 'status');
        }
        if (_isLocal) return _localList(companyId, status);
        try {
          final data =
              (await _ref
                      .read(dioProvider)
                      .get<List<dynamic>>(
                        _path(companyId),
                        queryParameters: status == null
                            ? null
                            : {'status': status},
                      ))
                  .data ??
              const [];
          final rows = data
              .whereType<Map>()
              .map(
                (e) =>
                    _serverRow(companyId, actor, Map<String, dynamic>.from(e)),
              )
              .toList();
          await _persist(companyId, actor, rows);
          return rows;
        } on DioException catch (error) {
          if (!_offline(error)) rethrow;
          return _localList(companyId, status);
        }
      });

  Future<int> unreadCount(String companyId) => _scoped(() async {
    _actor(companyId);
    if (_isLocal) return (await _localList(companyId, 'unread')).length;
    try {
      final row =
          (await _ref
                  .read(dioProvider)
                  .get<Map<String, dynamic>>(
                    '${_path(companyId)}/unread-count',
                  ))
              .data ??
          const {};
      final count = row['count'];
      if (count is! num || count < 0 || count != count.toInt()) {
        throw const FormatException('invalid_notification_count');
      }
      return count.toInt();
    } on DioException catch (error) {
      if (!_offline(error)) rethrow;
      return (await _localList(companyId, 'unread')).length;
    }
  });

  Future<AppNotification> markRead(String companyId, String id) =>
      _scoped(() => _update(companyId, id, 'read'));
  Future<AppNotification> resolve(String companyId, String id) =>
      _scoped(() => _update(companyId, id, 'resolved'));

  Future<AppNotification> _update(
    String company,
    String id,
    String status,
  ) async {
    final actor = _actor(company).id;
    if (id.isEmpty) throw ArgumentError.value(id, 'id');
    if (!_isLocal) {
      try {
        final row =
            (await _ref
                    .read(dioProvider)
                    .patch<Map<String, dynamic>>(
                      '${_path(company)}/${Uri.encodeComponent(id)}/${status == 'read' ? 'read' : 'resolve'}',
                    ))
                .data ??
            const {};
        final n = _serverRow(company, actor, row);
        if (n.id != id) throw const FormatException('notification_id_mismatch');
        await _persist(company, actor, [n]);
        return n;
      } on DioException catch (error) {
        if (!_offline(error)) rethrow;
      }
    }
    final db = await _ref.read(localDatabaseProvider.future);
    final store = LocalEntityStore(db);
    final old =
        store.getScoped('notification', _scope(company, actor), id) ??
        store.get('notification', '$company:$id');
    if (old == null || !_visible(company, actor, old)) {
      throw StateError('permission_denied');
    }
    final existing = AppNotification.fromJson(old);
    if (existing.status == 'resolved' || existing.status == 'expired') {
      return existing;
    }
    final now = DateTime.now().toUtc().toIso8601String();
    final updated = AppNotification.fromJson({
      ...old,
      'status': status,
      'read_at': old['read_at'] ?? now,
      if (status == 'resolved') 'resolved_at': now,
    });
    await _persist(company, actor, [updated]);
    return updated;
  }
}

final notificationsRepositoryProvider = Provider<NotificationsRepository>(
  (ref) => NotificationsRepository(ref),
);

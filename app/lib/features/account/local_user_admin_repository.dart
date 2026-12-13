import 'dart:convert';

import '../../core/database/repository_write_scope.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/authorization/access_registry.dart';
import '../../core/authorization/visitor_identity.dart';
export '../../core/authorization/access_registry.dart' show staffRoleTemplates;

import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/session/session_providers.dart';

part 'local_user_admin_scope.dart';

/// Shared local permission registry. Creating and editing staff is owner-only.
/// Cloud authorization remains the responsibility of the server's own guards.
const localUserPermissions = registeredPermissions;

class _LocalUserAdminImplementation {
  _LocalUserAdminImplementation(this._ref);

  final Ref _ref;

  Future<List<Map<String, dynamic>>> listForCompany(String companyId) async {
    final context = await _authorizedContext(companyId);
    final users = context.store
        .list('session_user')
        .where(
          (user) =>
              (user['local_only'] == true || user['is_local_admin'] == true) &&
              (user['is_local_admin'] == true ||
                  _scope(user, companyId) != null ||
                  (const [
                        'device-key-v1',
                        'password-v1',
                      ].contains(user['credential_mode']) &&
                      user['is_local_admin'] == false &&
                      user['id'].toString().startsWith(
                        'local-account:',
                      ))),
        )
        .map(
          (user) => user['is_local_admin'] == true
              ? {
                  ...user,
                  'companyRoles': [
                    {
                      'companyId': companyId,
                      'roles': ['owner'],
                      'permissions': registeredPermissions,
                    },
                  ],
                }
              : user,
        )
        .toList();
    users.add(VisitorIdentity(context.store).policyView(companyId));
    users.sort(
      (a, b) => (a['display_name'] ?? a['email'] ?? '')
          .toString()
          .toLowerCase()
          .compareTo(
            (b['display_name'] ?? b['email'] ?? '').toString().toLowerCase(),
          ),
    );
    return users;
  }

  Future<Map<String, dynamic>> create({
    required String companyId,
    required String email,
    required String displayName,
    required String password,
    List<String> permissions = const [],
    String? roleLabel,
  }) async {
    final context = await _authorizedContext(companyId);
    if (roleLabel != null && !staffRoleTemplates.containsKey(roleLabel)) {
      throw StateError('unsupported_role');
    }
    final normalizedEmail = _validateEmail(email);
    final normalizedName = _validateName(displayName);
    _validatePassword(password);
    final normalizedPermissions = _validatePermissions(permissions);
    if (context.store
        .list('session_user')
        .any(
          (user) =>
              user['email']?.toString().trim().toLowerCase() == normalizedEmail,
        )) {
      throw StateError('email_already_exists');
    }

    final id =
        'local-user-${DateTime.now().toUtc().microsecondsSinceEpoch}-'
        '${Random.secure().nextInt(0x7fffffff).toRadixString(16)}';
    final payload = <String, dynamic>{
      'id': id,
      'email': normalizedEmail,
      'display_name': normalizedName,
      'phone': null,
      'must_change_password': false,
      'is_local_admin': false,
      'is_active': true,
      'local_only': true,
      'companyRoles': [
        {
          'companyId': companyId,
          'roles': _rolesFor(normalizedPermissions),
          'role_label': ?roleLabel,
          'permissions': normalizedPermissions,
        },
      ],
    };
    final credential = await _stagePassword(context, id, password);
    _assertAuthorizedContext(context, companyId);
    context.store.database.transaction(() {
      _assertUniqueEmail(context.store, normalizedEmail);
      context.store.put(
        type: 'session_user',
        id: id,
        payload: {...payload, 'local_credential_id': credential},
      );
    });
    return {...payload, 'local_credential_id': credential};
  }

  Future<Map<String, dynamic>> update({
    required String companyId,
    required String userId,
    String? email,
    String? displayName,
    String? password,
    List<String>? permissions,
    String? roleLabel,
    bool? isActive,
  }) async {
    final context = await _authorizedContext(companyId);
    if (roleLabel != null && !staffRoleTemplates.containsKey(roleLabel)) {
      throw StateError('unsupported_role');
    }
    if (userId == guestPolicyId) {
      if (email != null || password != null || displayName != null) {
        throw StateError('guest_profile_not_an_account');
      }
      final identity = VisitorIdentity(context.store);
      context.store.database.transaction(() {
        _assertAuthorizedContext(context, companyId);
        identity.updatePolicy(
          companyId,
          permissions: permissions,
          isActive: isActive,
          actorId: context.actor['id'].toString(),
        );
      });
      return identity.policyView(companyId);
    }
    final current = context.store.get('session_user', userId);
    if (current == null ||
        (current['is_local_admin'] != true &&
            _scope(current, companyId) == null &&
            !((userId.startsWith('local-account:') ||
                    userId.startsWith('local-customer:')) &&
                const [
                  'device-key-v1',
                  'password-v1',
                ].contains(current['credential_mode'])))) {
      throw StateError('local_user_not_found');
    }
    if (current['local_only'] != true && current['is_local_admin'] != true) {
      throw StateError('cloud_user_requires_cloud_admin');
    }
    final deviceCustomer =
        userId.startsWith('local-account:') ||
        userId.startsWith('local-customer:');
    if (deviceCustomer &&
        (password != null ||
            email != null ||
            roleLabel != null ||
            (permissions != null &&
                permissions.any(
                  (p) => !deviceCustomerPermissionCeiling.contains(p),
                )))) {
      throw StateError('device_customer_permission_ceiling');
    }
    final targetBefore = jsonEncode(current);
    if (current['is_local_admin'] == true) {
      if (isActive == false) {
        throw StateError(
          context.actor['id'] == userId
              ? 'cannot_disable_self'
              : 'cannot_disable_last_local_admin',
        );
      }
      if (permissions != null &&
          !registeredPermissions.every(permissions.contains)) {
        throw StateError('root_permissions_managed_by_policy');
      }
    }
    final actorId = context.actor['id']?.toString();
    final nextEmail = email == null
        ? current['email']?.toString().trim().toLowerCase() ?? ''
        : _validateEmail(email);
    final currentEmail =
        current['email']?.toString().trim().toLowerCase() ?? '';
    final nextName = displayName == null
        ? current['display_name']?.toString() ?? ''
        : _validateName(displayName);
    if (nextEmail.isNotEmpty &&
        context.store
            .list('session_user')
            .any(
              (user) =>
                  user['id']?.toString() != userId &&
                  user['email']?.toString().trim().toLowerCase() == nextEmail,
            )) {
      throw StateError('email_already_exists');
    }
    if (nextEmail != currentEmail && password == null) {
      throw StateError('password_required_for_email_change');
    }
    if (password != null) _validatePassword(password);

    final currentScope =
        _scope(current, companyId) ??
        {
          'companyId': companyId,
          'roles': deviceCustomer ? ['customer'] : ['owner'],
          'permissions': deviceCustomer ? <String>[] : registeredPermissions,
        };
    final nextPermissions = permissions == null
        ? List<String>.from(currentScope['permissions'] as List? ?? const [])
        : _validatePermissions(permissions);
    final nextActive = isActive ?? current['is_active'] != false;
    if (actorId == userId && !nextActive) {
      throw StateError('cannot_disable_self');
    }
    _protectLastManager(
      users: context.store.list('session_user'),
      companyId: companyId,
      target: current,
      nextPermissions: nextPermissions,
      nextActive: nextActive,
    );

    final scopes = _scopes(current);
    final index = scopes.indexWhere(
      (scope) => scope['companyId']?.toString() == companyId,
    );
    if (index < 0) scopes.add(currentScope);
    final scopeIndex = index < 0 ? scopes.length - 1 : index;
    scopes[scopeIndex] = {
      ...scopes[scopeIndex],
      'roles': deviceCustomer ? const ['customer'] : _rolesFor(nextPermissions),
      'role_label': ?roleLabel,
      'permissions': nextPermissions,
    };
    final updated = <String, dynamic>{
      ...current,
      'email': nextEmail,
      'display_name': nextName,
      'is_active': nextActive,
      'local_only': true,
      'companyRoles': scopes,
    };
    final credential = password == null
        ? null
        : await _stagePassword(context, userId, password);
    _assertAuthorizedContext(context, companyId);
    context.store.database.transaction(() {
      final fresh = context.store.get('session_user', userId);
      if (fresh == null || jsonEncode(fresh) != targetBefore) {
        throw LocalWriteBlocked('local_user_changed_during_edit');
      }
      _assertUniqueEmail(context.store, nextEmail, exceptId: userId);
      _protectLastManager(
        users: context.store.list('session_user'),
        companyId: companyId,
        target: fresh,
        nextPermissions: nextPermissions,
        nextActive: nextActive,
      );
      context.store.put(
        type: 'session_user',
        id: userId,
        payload: {...updated, 'local_credential_id': ?credential},
      );
      if (deviceCustomer) {
        final event =
            'device-customer-${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(0x7fffffff)}';
        context.store.put(
          type: 'audit_event',
          id: event,
          payload: {
            'id': event,
            'action': 'device_customer_permissions_changed',
            'actor_id': actorId,
            'account_id': userId,
            'company_id': companyId,
            'permissions': nextPermissions,
            'is_active': nextActive,
          },
        );
      }
    });
    return {...updated, 'local_credential_id': ?credential};
  }

  Future<Map<String, dynamic>> setActive({
    required String companyId,
    required String userId,
    required bool isActive,
  }) => update(companyId: companyId, userId: userId, isActive: isActive);

  Map<String, dynamic>? _scope(Map<String, dynamic> user, String companyId) {
    for (final scope in _scopes(user)) {
      if (scope['companyId']?.toString() == companyId) return scope;
    }
    return null;
  }

  List<Map<String, dynamic>> _scopes(Map<String, dynamic> user) =>
      (user['companyRoles'] as List? ?? const [])
          .whereType<Map>()
          .map((scope) => Map<String, dynamic>.from(scope))
          .toList();

  void _protectLastManager({
    required List<Map<String, dynamic>> users,
    required String companyId,
    required Map<String, dynamic> target,
    required List<String> nextPermissions,
    required bool nextActive,
  }) {
    if (_isLocalAdmin(target) &&
        users.where(_isActive).where(_isLocalAdmin).length <= 1 &&
        !nextActive) {
      throw StateError('cannot_disable_last_local_admin');
    }
    final wasManager = _isCompanyManager(target, companyId);
    final remainsManager = _isCompanyManagerWithPermissions(
      target,
      companyId,
      nextPermissions,
    );
    if (wasManager &&
        (!nextActive || !remainsManager) &&
        users
                .where(_isActive)
                .where((user) => _isCompanyManager(user, companyId))
                .length <=
            1) {
      throw StateError('cannot_disable_last_manager');
    }
  }

  bool _isCompanyManager(Map<String, dynamic> user, String companyId) {
    final scope = _scope(user, companyId);
    if (scope == null) return false;
    return _isCompanyManagerWithPermissions(
      user,
      companyId,
      scope['permissions'] as List? ?? const [],
    );
  }

  bool _isCompanyManagerWithPermissions(
    Map<String, dynamic> user,
    String companyId,
    Iterable<Object?> permissions,
  ) {
    final scope = _scope(user, companyId);
    if (scope == null) return false;
    final normalizedPermissions = permissions.map((v) => v.toString());
    return normalizedPermissions.contains('companies:manage');
  }

  bool _isLocalAdmin(Map<String, dynamic> user) =>
      user['is_local_admin'] == true;
  bool _isActive(Map<String, dynamic> user) =>
      user['is_active'] != false && user['is_active'] != 0;

  String _validateEmail(String value) {
    final email = value.trim().toLowerCase();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      throw StateError('invalid_email');
    }
    return email;
  }

  String _validateName(String value) {
    final name = value.trim();
    if (name.isEmpty) throw StateError('name_required');
    return name;
  }

  void _validatePassword(String value) {
    if (value.length < 8) throw StateError('password_too_short');
  }

  List<String> _validatePermissions(Iterable<String> permissions) {
    final values = permissions.toSet().toList();
    if (values.any(
      (permission) => !localUserPermissions.contains(permission),
    )) {
      throw StateError('unsupported_permission');
    }
    return [
      for (final permission in localUserPermissions)
        if (values.contains(permission)) permission,
    ];
  }

  List<String> _rolesFor(List<String> permissions) {
    if (permissions.contains('companies:manage')) return const ['admin'];
    return const ['member'];
  }
}

class _AuthorizedContext {
  const _AuthorizedContext(
    this.store,
    this.actor,
    this.actorSnapshot,
    this.companyId,
    this.fence,
  );
  final Object fence;
  final String actorSnapshot;
  final String companyId;
  final LocalEntityStore store;
  final Map<String, dynamic> actor;
}

final localUserAdminRepositoryProvider = Provider<LocalUserAdminRepository>(
  (ref) => LocalUserAdminRepository(ref),
);

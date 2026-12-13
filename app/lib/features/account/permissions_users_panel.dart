import '../../core/authorization/access_registry.dart';
import '../../core/authorization/native_imported_role.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';
import '../auth/auth_repository.dart';
import 'company_admin_repository.dart';
import 'local_user_admin_repository.dart';

class PermissionsUsersPanel extends StatelessWidget {
  const PermissionsUsersPanel({super.key, 
    required this.session,
    required this.companyId,
    required this.companyName,
    required this.readOnly,
    this.cloudMode = false,
    this.userCategory = 'administration',
    this.canManageCloudUsers = false,
    required this.busy,
    required this.usersFuture,
    required this.selectedUserId,
    required this.onUserChanged,
    required this.onAdd,
    required this.onEdit,
    required this.onPermissionChanged,
    required this.onActiveChanged,
    required this.onRetry,
    this.onRevokeMembership,
    this.onAddRole,
    this.onRemoveRole,
  });

  final SessionUser session;
  final String companyId;
  final String companyName;
  final bool readOnly;
  final bool cloudMode;
  final String userCategory;
  final bool canManageCloudUsers;
  final bool busy;
  final Future<List<Map<String, dynamic>>> usersFuture;
  final String? selectedUserId;
  final ValueChanged<String> onUserChanged;
  final VoidCallback? onAdd;
  final ValueChanged<Map<String, dynamic>>? onEdit;
  final void Function(Map<String, dynamic>, String, bool)? onPermissionChanged;
  final void Function(Map<String, dynamic>, bool)? onActiveChanged;
  final VoidCallback onRetry;
  final ValueChanged<Map<String, dynamic>>? onRevokeMembership;
  final ValueChanged<Map<String, dynamic>>? onAddRole;
  final void Function(Map<String, dynamic>, String)? onRemoveRole;

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, dynamic>>>(
    future: usersFuture,
    builder: (context, snapshot) {
      final strings = context.strings;
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return Card(
          child: ListTile(
            leading: const Icon(Icons.error_outline),
            title: Text(strings.loadUsersError),
            subtitle: Text(_errorMessage(strings, snapshot.error)),
            trailing: IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: strings.retry,
              onPressed: onRetry,
            ),
          ),
        );
      }
      final users = (snapshot.data ?? const <Map<String, dynamic>>[]).where((user) =>
        cloudMode || (userCategory == 'visitors' ? user['is_guest'] == true : user['is_guest'] != true)).toList();
      if (users.isEmpty) {
        return Card(
          child: ListTile(
            leading: const Icon(Icons.people_outline),
            title: Text(strings.noUsers),
            trailing: cloudMode && canManageCloudUsers
                ? FilledButton.icon(
                    onPressed: busy ? null : onAdd,
                    icon: const Icon(Icons.person_add),
                    label: Text(strings.grantMembership),
                  )
                : (!cloudMode && onAdd != null
                      ? FilledButton.icon(
                          onPressed: busy ? null : onAdd,
                          icon: const Icon(Icons.person_add),
                          label: Text(strings.addUser),
                        )
                      : null),
          ),
        );
      }
      final selected = users.any((user) => user['id'].toString() == selectedUserId)
          ? selectedUserId
          : users.first['id'].toString();
      final user = users.firstWhere((item) => item['id'].toString() == selected);
      final scope = _scope(user, companyId);
      final root = user['is_local_admin'] == true;
      final visitor = user['is_guest'] == true;
      final editablePermissions = visitor ? guestPermissionCeiling : localUserPermissions;
      final permissions = {
        if (root) ...registeredPermissions,
        ...((scope?['permissions'] as List?) ?? const []).map((item) => item.toString()),
      };
      final screenPermissions = permissions.where((item) => item.startsWith('screen:')).toList()..sort();
      final servicePermissions = permissions.where((item) => !item.startsWith('screen:')).toList()..sort();
      final roles = (scope?['roles'] as List? ?? const []).map((item) => item.toString()).toSet().toList()..sort();
      final active = user['is_active'] != false;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(strings.userManagementTitle, style: Theme.of(context).textTheme.titleMedium)),
                      if (cloudMode && canManageCloudUsers)
                        IconButton(
                          onPressed: busy ? null : onAdd,
                          icon: const Icon(Icons.person_add_alt_1),
                          tooltip: strings.grantMembership,
                        ),
                      if (!cloudMode && userCategory == 'administration' && onAdd != null)
                        IconButton(
                          onPressed: busy ? null : onAdd,
                          icon: const Icon(Icons.person_add_alt_1),
                          tooltip: strings.addUser,
                        ),
                    ],
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: selected,
                    decoration: InputDecoration(labelText: strings.selectUser),
                    items: [for (final item in users) DropdownMenuItem(value: item['id'].toString(), child: Text(_displayName(item)))],
                    onChanged: busy ? null : (value) { if (value != null) onUserChanged(value); },
                  ),
                  const SizedBox(height: 10),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(child: Text(_initial(item: user))),
                    title: Text(_displayName(user)),
                    subtitle: Text(visitor ? 'دخول مباشر دون كلمة مرور' : root ? 'صلاحيات كاملة وفق سياسة الإدارة الرئيسية' : '${user['email'] ?? ''}\n${active ? strings.active : strings.disabled}'),
                    isThreeLine: false,
                    trailing: cloudMode && canManageCloudUsers
                        ? IconButton(
                            onPressed: busy || onRevokeMembership == null ? null : () => onRevokeMembership!(user),
                            icon: const Icon(Icons.person_remove_alt_1),
                            tooltip: strings.revokeMembership,
                          )
                        : (!cloudMode && !visitor && !root && onEdit != null
                            ? IconButton(onPressed: busy ? null : () => onEdit!(user), icon: const Icon(Icons.edit_outlined), tooltip: strings.editUser)
                            : null),
                  ),
                  if (!root && !visitor && scope?['role_label'] != null)
                    Text(scope!['role_label'].toString()),
                  if (cloudMode && user['membership_granted_at'] != null)
                    Align(alignment: AlignmentDirectional.centerStart, child: Text('${strings.cloudMembers}: ${user['membership_granted_at']}')),
                  if (cloudMode) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(child: Text(strings.companyRoles, style: Theme.of(context).textTheme.titleSmall)),
                        if (canManageCloudUsers)
                          TextButton.icon(
                            onPressed: busy ? null : () => onAddRole?.call(user),
                            icon: const Icon(Icons.add),
                            label: Text(strings.addRole),
                          ),
                      ],
                    ),
                    if (roles.isEmpty)
                      Text(strings.noUsers)
                    else
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final role in roles)
                            if (canManageCloudUsers && (cloudAssignableRoles.contains(role) || isNativeImportedRole(role)) && role != 'admin')
                              InputChip(
                                label: Text(strings.roleLabel(role)),
                                onDeleted: busy || onRemoveRole == null ? null : () => onRemoveRole!(user, role),
                                deleteButtonTooltipMessage: strings.removeRole,
                              )
                            else
                              Chip(label: Text(strings.roleLabel(role))),
                        ],
                      ),
                    const SizedBox(height: 4),
                    Text(strings.cloudUsersReadOnly),
                  ],
                  if (onActiveChanged != null && !root)
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      value: active,
                      title: Text(active ? strings.disableAccount : strings.enableAccount),
                      subtitle: Text(active ? strings.disableAccountHelp : strings.enableAccountHelp),
                      onChanged: busy || user['id']?.toString() == session.id ? null : (value) => onActiveChanged!(user, value),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('${strings.permissionsTitle} — $companyName', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(cloudMode ? strings.effectiveCompanyPermissions : strings.permissionScopeHelp),
                  const SizedBox(height: 8),
                  if (cloudMode && permissions.isEmpty) Text(strings.noUsers),
                  if (cloudMode && screenPermissions.isNotEmpty) ...[
                    Text(strings.screenPermissions, style: Theme.of(context).textTheme.titleSmall),
                    for (final permission in screenPermissions)
                      _CloudPermissionRow(permission: permission),
                  ],
                  if (cloudMode && servicePermissions.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(strings.servicePermissions, style: Theme.of(context).textTheme.titleSmall),
                    for (final permission in servicePermissions)
                      _CloudPermissionRow(permission: permission),
                  ],
                  if (!cloudMode) ...[
                    Text(strings.screenPermissions, style: Theme.of(context).textTheme.titleSmall),
                    for (final permission in editablePermissions.where((item) => item.startsWith('screen:')))
                      _PermissionRow(
                        permission: permission,
                        granted: permissions.contains(permission),
                        disabled: root || readOnly || busy || scope == null,
                        onChanged: onPermissionChanged == null ? null : (value) => onPermissionChanged!(user, permission, value),
                      ),
                    const SizedBox(height: 8),
                    Text(strings.servicePermissions, style: Theme.of(context).textTheme.titleSmall),
                    for (final permission in editablePermissions.where((item) => !item.startsWith('screen:')))
                      _PermissionRow(
                        permission: permission,
                        granted: permissions.contains(permission),
                        disabled: root || readOnly || busy || scope == null,
                        onChanged: onPermissionChanged == null ? null : (value) => onPermissionChanged!(user, permission, value),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ],
      );
    },
  );

  static Map<String, dynamic>? _scope(Map<String, dynamic> user, String companyId) {
    for (final item in (user['companyRoles'] as List? ?? const [])) {
      if (item is Map && item['companyId']?.toString() == companyId) return Map<String, dynamic>.from(item);
    }
    return null;
  }

  static String _displayName(Map<String, dynamic> user) {
    final name = user['display_name']?.toString().trim();
    return name == null || name.isEmpty ? user['email']?.toString() ?? '' : name;
  }

  static String _initial({required Map<String, dynamic> item}) {
    final value = _displayName(item);
    return value.isEmpty ? '?' : value.substring(0, 1).toUpperCase();
  }

  static String _errorMessage(AppStrings strings, Object? error) {
    if (error is DioException) {
      final status = error.response?.statusCode;
      if (status == 401) return strings.cloudMembersUnauthorized;
      if (status == 403) return strings.cloudMembersForbidden;
      if (status == 400) return strings.cloudMutationBadRequest;
      if (status == 404) return strings.cloudMutationNotFound;
      if (status == 409) return strings.cloudMutationConflict;
      if (status != null && status >= 500) return strings.cloudMutationServerError;
      if (error.response == null || error.type == DioExceptionType.connectionError || error.type == DioExceptionType.connectionTimeout || error.type == DioExceptionType.receiveTimeout) return strings.cloudMembersNetworkError;
    }
    if (error is FormatException) return strings.cloudMembersInvalidResponse;
    return strings.loadUsersError;
  }
}

class _CloudPermissionRow extends StatelessWidget {
  const _CloudPermissionRow({required this.permission});
  final String permission;

  @override
  Widget build(BuildContext context) => ListTile(
    dense: true,
    leading: const Icon(Icons.check_circle_outline),
    title: Text(context.strings.permissionLabel(permission)),
    subtitle: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.strings.permissionDescription(permission)),

      ],
    ),
  );
}

class _PermissionRow extends StatelessWidget {
  const _PermissionRow({required this.permission, required this.granted, required this.disabled, required this.onChanged});

  final String permission;
  final bool granted;
  final bool disabled;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = granted ? Colors.green.shade700 : theme.colorScheme.error;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2),
      padding: const EdgeInsetsDirectional.only(start: 10, end: 2, top: 2, bottom: 2),
      decoration: BoxDecoration(
        color: granted ? Colors.green.withValues(alpha: 0.06) : theme.colorScheme.error.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(granted ? Icons.check_circle : Icons.cancel_outlined, size: 16, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  context.strings.permissionLabel(permission),
                  style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  disabled ? (granted ? 'مُمنوح وفق السياسة' : 'غير مُمنوح') : (granted ? 'مُمنوح' : 'غير مُمنوح'),
                  style: theme.textTheme.labelSmall?.copyWith(color: color),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          Transform.scale(
            scale: 0.78,
            child: Switch.adaptive(
              value: granted,
              onChanged: disabled || onChanged == null ? null : (value) => onChanged!(value),
            ),
          ),
        ],
      ),
    );
  }
}

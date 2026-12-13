import '../../core/widgets/header_tools.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';

import '../../core/localization/app_strings.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../auth/auth_repository.dart';
import 'company_admin_repository.dart';
import 'local_user_editor.dart';
import 'local_user_admin_repository.dart';
import 'permissions_users_panel.dart';
import 'package:app/core/widgets/status_snack.dart';

part 'permissions_cloud_mutations.dart';

/// Company-scoped permission administration and local user management live in
/// one flow. The local repository is still the final authorization boundary;
/// this screen never combines permissions from two companies.
class PermissionsScreen extends ConsumerStatefulWidget {
  const PermissionsScreen({super.key});

  @override
  ConsumerState<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends ConsumerState<PermissionsScreen>
    with _PermissionsCloudMutations {
  String? _companyId;
  String? _userId;
  String? _usersCompanyId;
  Future<List<Map<String, dynamic>>>? _usersFuture;
  @override
  bool _busy = false;
  String _userCategory = 'administration';

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final session = ref.watch(sessionProvider).asData?.value;
    final companies = ref.watch(localCompaniesProvider);
    if (session == null) {
      return Scaffold(body: Center(child: Text(strings.signInRequired)));
    }

    final companyRows = _companyRows(
      session,
      companies.asData?.value ?? const [],
    );
    final companyId = _validCompanyId(session, companyRows);
    final companyName = _companyName(companyId, companyRows, strings);
    final settings = ref.watch(networkSettingsProvider);
    final readOnly = !session.isLocalOnly;
    final canViewCloudUsers =
        readOnly &&
        companyId.isNotEmpty &&
        session.hasPermissionFor(companyId, 'screen:permissions') &&
        session.hasPermissionFor(companyId, 'companies:manage');
    final canManageCloudUsers =
        canViewCloudUsers &&
        session.hasPermissionFor(companyId, 'users:manage');
    if (readOnly &&
        (companyRows.isEmpty || (companyId.isNotEmpty && !canViewCloudUsers))) {
      return Scaffold(body: Center(child: Text(strings.permissionDenied)));
    }

    return Scaffold(
      appBar: AppBar(
        actions: const [HeaderTools()],
        title: Text(strings.permissionsTitle),
      ),
      body: ListView(
        key: const PageStorageKey<String>('permissions_scroll'),
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: Icon(
                settings.isOfflineFirst
                    ? Icons.cloud_off_outlined
                    : Icons.cloud_done_outlined,
              ),
              title: Text(
                settings.syncEnabled
                    ? strings.syncEnabled
                    : strings.syncDisabled,
              ),
              subtitle: Text(
                readOnly
                    ? strings.cloudUsersReadOnly
                    : strings.localPermissionsNotice,
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (!readOnly) ...[
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'administration', label: Text('الإدارة')),
                ButtonSegment(
                  value: 'visitors',
                  label: Text('العملاء والزوار'),
                ),
              ],
              selected: {_userCategory},
              showSelectedIcon: false,
              onSelectionChanged: (values) => setState(() {
                _userCategory = values.first;
                _userId = null;
              }),
            ),
            const SizedBox(height: 12),
          ],
          if (companyRows.isEmpty)
            Card(
              child: ListTile(
                leading: const Icon(Icons.info_outline),
                title: Text(strings.noCompanyScope),
              ),
            )
          else ...[
            DropdownButtonFormField<String>(
              initialValue: companyId.isEmpty ? null : companyId,
              decoration: InputDecoration(
                labelText: strings.selectCompany,
                helperText: strings.companyIsolationNotice,
              ),
              items: [
                for (final row in companyRows)
                  DropdownMenuItem(
                    value: row['id'].toString(),
                    child: Text(
                      _companyName(row['id'].toString(), companyRows, strings),
                    ),
                  ),
              ],
              onChanged: _busy
                  ? null
                  : (value) {
                      if (value == null) return;
                      ref.read(selectedCompanyProvider.notifier).select(value);
                      setState(() {
                        _companyId = value;
                        _userId = null;
                        _usersFuture = null;
                        _usersCompanyId = null;
                      });
                    },
            ),
            const SizedBox(height: 12),
            if (companyId.isEmpty)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: Text(strings.selectCompanyForMembers),
                ),
              )
            else
              PermissionsUsersPanel(
                session: session,
                userCategory: _userCategory,
                companyId: companyId,
                companyName: companyName,
                readOnly: readOnly,
                cloudMode: readOnly,
                canManageCloudUsers: canManageCloudUsers,
                busy: _busy,
                usersFuture: _usersFor(session, companyId),
                selectedUserId: _userId,
                onUserChanged: (value) => setState(() => _userId = value),
                onAdd: !readOnly && _userCategory != 'administration'
                    ? null
                    : readOnly
                    ? (canManageCloudUsers
                          ? () => _grantCloudMembership(companyId)
                          : null)
                    : () => _openUserEditor(companyId: companyId),
                onEdit: readOnly
                    ? null
                    : (user) =>
                          _openUserEditor(companyId: companyId, user: user),
                onPermissionChanged: readOnly
                    ? null
                    : (user, permission, granted) => _changePermission(
                        companyId,
                        user,
                        permission,
                        granted,
                      ),
                onActiveChanged: readOnly
                    ? null
                    : (user, active) => _changeActive(companyId, user, active),
                onRetry: () => setState(() => _usersFuture = null),
                onRevokeMembership: canManageCloudUsers
                    ? (user) => _revokeCloudMembership(companyId, user)
                    : null,
                onAddRole: canManageCloudUsers
                    ? (user) => _assignCloudRole(companyId, user)
                    : null,
                onRemoveRole: canManageCloudUsers
                    ? (user, role) => _removeCloudRole(companyId, user, role)
                    : null,
              ),
          ],
        ],
      ),
    );
  }

  List<Map<String, dynamic>> _companyRows(
    SessionUser session,
    List<Map<String, dynamic>> localCompanies,
  ) {
    final allowed = <String>{
      for (final entry in session.companyRoles.entries)
        if (session.isLocalOnly ||
            (entry.value.permissions.contains('companies:manage') &&
                entry.value.permissions.contains('screen:permissions')))
          entry.key,
    };
    if (session.isLocalAdmin) {
      allowed.addAll(localCompanies.map((row) => row['id'].toString()));
    }
    final rows = <Map<String, dynamic>>[];
    for (final id in allowed) {
      final local = localCompanies.where((row) => row['id'].toString() == id);
      rows.add(local.isEmpty ? {'id': id} : local.first);
    }
    rows.sort((a, b) => a['id'].toString().compareTo(b['id'].toString()));
    return rows;
  }

  String _validCompanyId(SessionUser session, List<Map<String, dynamic>> rows) {
    final selected = _companyId ?? ref.read(selectedCompanyProvider);
    if (selected != null &&
        rows.any((row) => row['id'].toString() == selected)) {
      return selected;
    }
    return rows.length == 1 ? rows.single['id'].toString() : '';
  }

  String _companyName(
    String id,
    List<Map<String, dynamic>> rows,
    AppStrings strings,
  ) {
    final row = rows.where((item) => item['id'].toString() == id);
    if (row.isEmpty) return id;
    final value = strings.isArabic
        ? row.first['name_ar'] ?? row.first['name_en']
        : row.first['name_en'] ?? row.first['name_ar'];
    return value?.toString().trim().isNotEmpty == true ? value.toString() : id;
  }

  Future<List<Map<String, dynamic>>> _loadUsers(
    SessionUser session,
    String companyId,
  ) async {
    if (session.isLocalOnly) {
      return ref
          .read(localUserAdminRepositoryProvider)
          .listForCompany(companyId);
    }
    return ref.read(companyAdminRepositoryProvider).cloudUsers(companyId);
  }

  Future<List<Map<String, dynamic>>> _usersFor(
    SessionUser session,
    String companyId,
  ) {
    if (_usersFuture == null || _usersCompanyId != companyId) {
      _usersCompanyId = companyId;
      _usersFuture = _loadUsers(session, companyId);
    }
    return _usersFuture!;
  }

  Future<void> _changePermission(
    String companyId,
    Map<String, dynamic> user,
    String permission,
    bool granted,
  ) async {
    final scope = _scope(user, companyId);
    if (scope == null) return;
    final permissions = {
      ...((scope['permissions'] as List?) ?? const []).map(
        (item) => item.toString(),
      ),
    };
    if (granted) {
      permissions.add(permission);
    } else {
      permissions.remove(permission);
    }
    await _runBusy(() async {
      await ref
          .read(localUserAdminRepositoryProvider)
          .update(
            companyId: companyId,
            userId: user['id'].toString(),
            permissions: [
              for (final item in localUserPermissions)
                if (permissions.contains(item)) item,
            ],
          );
      _refreshUsers();
    });
  }

  Future<void> _changeActive(
    String companyId,
    Map<String, dynamic> user,
    bool active,
  ) async {
    final strings = context.strings;
    if (!active) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(strings.disableAccount),
          content: Text(strings.disableAccountHelp),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(strings.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(strings.disable),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    await _runBusy(() async {
      await ref
          .read(localUserAdminRepositoryProvider)
          .setActive(
            companyId: companyId,
            userId: user['id'].toString(),
            isActive: active,
          );
      _refreshUsers();
    });
  }

  Future<void> _openUserEditor({
    required String companyId,
    Map<String, dynamic>? user,
  }) async {
    if (_busy) return;
    final actor = ref.read(sessionProvider).asData?.value;
    final existingScope = _scope(user, companyId);
    String? savedUser;
    setState(() => _busy = true);
    try {
      final result = await showLocalUserEditor(
        context,
        user: user == null
            ? null
            : {...user, 'role_label': existingScope?['role_label']},
        initialPermissions: {
          ...((existingScope?['permissions'] as List?) ?? const []).map(
            (v) => v.toString(),
          ),
        },
        onSave: (input) async {
          if (!mounted ||
              !identical(actor, ref.read(sessionProvider).asData?.value) ||
              ref.read(selectedCompanyProvider) != companyId) {
            throw StateError('user_editor_context_changed');
          }
          final repo = ref.read(localUserAdminRepositoryProvider);
          final permissions = (input['permissions'] as List).cast<String>();
          final saved = user == null
              ? await repo.create(
                  companyId: companyId,
                  email: input['email'] as String,
                  displayName: input['name'] as String,
                  password: input['password'] as String,
                  permissions: permissions,
                  roleLabel: input['role_label'] as String?,
                )
              : await repo.update(
                  companyId: companyId,
                  userId: user['id'].toString(),
                  displayName: input['name'] as String,
                  password: (input['password'] as String).isEmpty
                      ? null
                      : input['password'] as String,
                  permissions: permissions,
                  roleLabel: input['role_label'] as String?,
                );
          savedUser = saved['id']?.toString();
        },
      );
      if (result != null &&
          mounted &&
          identical(actor, ref.read(sessionProvider).asData?.value) &&
          ref.read(selectedCompanyProvider) == companyId) {
        _userId = savedUser;
        _refreshUsers();
        _notice(context.strings.savedLocally);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _runBusy(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) _notice(context.strings.savedLocally);
    } catch (error) {
      if (mounted) _notice(_errorMessage(error, context.strings), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void _refreshUsers() {
    _usersFuture = null;
    if (mounted) setState(() {});
  }

  @override
  Map<String, dynamic>? _scope(Map<String, dynamic>? user, String companyId) {
    if (user == null) return null;
    for (final item in (user['companyRoles'] as List? ?? const [])) {
      if (item is Map && item['companyId']?.toString() == companyId) {
        return Map<String, dynamic>.from(item);
      }
    }
    return null;
  }

  String _errorMessage(Object error, AppStrings strings) {
    final code = error is StateError ? error.message : null;
    switch (code) {
      case 'guest_admin_permission_forbidden':
        return 'لا يمكن منح صلاحيات إدارية للزائر.';
      case 'root_permissions_managed_by_policy':
        return 'صلاحيات المستخدم الرئيسي ثابتة وفق سياسة النظام.';
      case 'permission_denied':
        return strings.permissionDenied;
      case 'cannot_disable_self':
        return strings.cannotDisableSelf;
      case 'cannot_disable_last_local_admin':
        return strings.cannotDisableLastLocalAdmin;
      case 'cannot_disable_last_manager':
        return strings.cannotDisableLastManager;
      case 'email_already_exists':
        return strings.emailAlreadyExists;
      case 'password_too_short':
        return strings.passwordTooShort;
      case 'invalid_email':
        return strings.invalidEmail;
      case 'name_required':
        return strings.nameRequired;
      default:
        return strings.saveError;
    }
  }

  @override
  void _notice(String message, {bool error = false}) {
    // R172: نفس التوجيه المركزي — الأحمر للخطأ، والتصنيف التلقائي للبقية.
    if (error) {
      showStatusSnack(context, message, status: SnackStatus.error);
    } else {
      showAutoSnack(context, message);
    }
  }
}

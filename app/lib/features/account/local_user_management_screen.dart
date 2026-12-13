import '../../core/widgets/header_tools.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'company_admin_repository.dart';
import 'local_user_admin_repository.dart';
import 'local_user_editor.dart';
import 'package:app/core/widgets/status_snack.dart';

class LocalUserManagementScreen extends ConsumerStatefulWidget {
  const LocalUserManagementScreen({super.key, this.companyId});

  final String? companyId;

  @override
  ConsumerState<LocalUserManagementScreen> createState() =>
      _LocalUserManagementScreenState();
}

class _LocalUserManagementScreenState
    extends ConsumerState<LocalUserManagementScreen> {
  String? _companyId;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final companies = ref.watch(localCompaniesProvider);
    final selectedCompanyId =
        widget.companyId ?? _companyId ?? ref.watch(selectedCompanyProvider);
    return Scaffold(
      appBar: AppBar(
        actions: const [HeaderTools()],
        title: Text(arabic ? 'المستخدمون المحليون' : 'Local users'),
      ),
      body: companies.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _Message(
          text: arabic
              ? 'تعذر تحميل الشركات: $error'
              : 'Could not load companies: $error',
        ),
        data: (items) {
          if (items.isEmpty) {
            return _Message(
              text: arabic
                  ? 'لا توجد شركة محلية لاختيارها.'
                  : 'There is no local company to select.',
            );
          }
          final company =
              selectedCompanyId != null &&
                  items.any(
                    (item) => item['id'].toString() == selectedCompanyId,
                  )
              ? selectedCompanyId
              : items.first['id'].toString();
          return _UserList(
            arabic: arabic,
            companies: items,
            companyId: company,
            canChangeCompany: widget.companyId == null,
            busy: _busy,
            currentUserId: ref.watch(sessionProvider).value?.id,
            onCompanyChanged: (id) => setState(() => _companyId = id),
            onAdd: () => _openEditor(companyId: company),
            onEdit: (user) => _openEditor(companyId: company, user: user),
            onToggle: (user, active) => _toggle(company, user, active, arabic),
          );
        },
      ),
    );
  }

  Future<void> _openEditor({
    required String companyId,
    Map<String, dynamic>? user,
  }) async {
    if (_busy) return;
    final actor = ref.read(sessionProvider).asData?.value;
    final existingScope = _scope(user, companyId);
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
          if (user == null) {
            await repo.create(
              companyId: companyId,
              email: input['email'] as String,
              displayName: input['name'] as String,
              password: input['password'] as String,
              permissions: permissions,
              roleLabel: input['role_label'] as String?,
            );
          } else {
            await repo.update(
              companyId: companyId,
              userId: user['id'].toString(),
              displayName: input['name'] as String,
              password: (input['password'] as String).isEmpty
                  ? null
                  : input['password'] as String,
              permissions: permissions,
              roleLabel: input['role_label'] as String?,
            );
          }
        },
      );
      if (result != null &&
          mounted &&
          identical(actor, ref.read(sessionProvider).asData?.value) &&
          ref.read(selectedCompanyProvider) == companyId) {
        setState(() {});
        _notice(
          Localizations.localeOf(context).languageCode == 'ar'
              ? 'تم الحفظ على هذا الجهاز فقط.'
              : 'Saved on this device only.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggle(
    String companyId,
    Map<String, dynamic> user,
    bool active,
    bool arabic,
  ) async {
    if (!active) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(arabic ? 'تعطيل الحساب؟' : 'Disable account?'),
          content: Text(
            arabic ? 'لن يستطيع هذا المستخدم الدخول محلياً من هذا الجهاز.' : 'This user will not be able to sign in locally on this device.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(arabic ? 'إلغاء' : 'Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(arabic ? 'تعطيل' : 'Disable'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(localUserAdminRepositoryProvider)
          .setActive(
            companyId: companyId,
            userId: user['id'].toString(),
            isActive: active,
          );
      if (mounted) {
        _notice(
          arabic
              ? 'تم تحديث حالة الحساب محلياً.'
              : 'Account status updated locally.',
        );
      }
    } catch (error) {
      if (mounted) _notice(_errorMessage(error, arabic), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Map<String, dynamic>? _scope(Map<String, dynamic>? user, String companyId) {
    if (user == null) return null;
    for (final value in (user['companyRoles'] as List? ?? const [])) {
      if (value is Map && value['companyId']?.toString() == companyId) {
        return Map<String, dynamic>.from(value);
      }
    }
    return null;
  }

  void _notice(String message, {bool error = false}) {
    // R172: نفس التوجيه المركزي — الأحمر للخطأ، والتصنيف التلقائي للبقية.
    if (error) {
      showStatusSnack(context, message, status: SnackStatus.error);
    } else {
      showAutoSnack(context, message);
    }
  }

  String _errorMessage(Object error, bool arabic) {
    final code = error is StateError ? error.message : null;
    final messages = <String, String>{
      'permission_denied': arabic
          ? 'لا تملك صلاحية إدارة مستخدمي هذه الشركة.'
          : 'You cannot manage users for this company.',
      'cannot_disable_self': arabic
          ? 'لا يمكنك تعطيل حسابك.'
          : 'You cannot disable your own account.',
      'cannot_disable_last_local_admin': arabic
          ? 'لا يمكن تعطيل آخر مدير محلي.'
          : 'The last local admin cannot be disabled.',
      'cannot_disable_last_manager': arabic
          ? 'لا يمكن إزالة آخر مدير للشركة.'
          : 'The last company manager cannot be removed.',
      'email_already_exists': arabic
          ? 'البريد مستخدم محلياً بالفعل.'
          : 'This email is already used locally.',
      'password_too_short': arabic
          ? 'كلمة المرور يجب أن تكون 8 أحرف على الأقل.'
          : 'Password must be at least 8 characters.',
    };
    return messages[code] ??
        (arabic ? 'تعذر حفظ المستخدم: $error' : 'Could not save user: $error');
  }
}

class _UserList extends StatelessWidget {
  const _UserList({
    required this.arabic,
    required this.companies,
    required this.companyId,
    required this.canChangeCompany,
    required this.busy,
    required this.currentUserId,
    required this.onCompanyChanged,
    required this.onAdd,
    required this.onEdit,
    required this.onToggle,
  });

  final bool arabic;
  final List<Map<String, dynamic>> companies;
  final String companyId;
  final bool canChangeCompany;
  final bool busy;
  final String? currentUserId;
  final ValueChanged<String> onCompanyChanged;
  final VoidCallback onAdd;
  final ValueChanged<Map<String, dynamic>> onEdit;
  final void Function(Map<String, dynamic>, bool) onToggle;

  @override
  Widget build(BuildContext context) {
    final users = FutureBuilder<List<Map<String, dynamic>>>(
      future: ProviderScope.containerOf(context)
          .read(localUserAdminRepositoryProvider)
          .listForCompany(companyId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Expanded(
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return Expanded(child: _Message(text: snapshot.error.toString()));
        }
        final items = snapshot.data ?? const <Map<String, dynamic>>[];
        if (items.isEmpty) {
          return Expanded(
            child: _Message(
              text: arabic
                  ? 'لا يوجد مستخدمون لهذه الشركة.'
                  : 'No users for this company.',
            ),
          );
        }
        return Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.only(top: 12, bottom: 24),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final user = items[index];
              final active = user['is_active'] != false;
              final self = user['id']?.toString() == currentUserId;
              return Card(
                child: ListTile(
                  isThreeLine: true,
                  title: Text(
                    user['display_name']?.toString().isNotEmpty == true
                        ? user['display_name'].toString()
                        : user['email'].toString(),
                  ),
                  subtitle: Text(
                    '${user['email']}\n${active ? (arabic ? 'نشط' : 'Active') : (arabic ? 'معطل' : 'Disabled')}',
                  ),
                  leading: CircleAvatar(
                    child: Text(
                      (user['display_name'] ?? user['email'])
                          .toString()
                          .substring(0, 1)
                          .toUpperCase(),
                    ),
                  ),
                  trailing: Wrap(
                    spacing: 4,
                    children: [
                      IconButton(
                        onPressed: busy ? null : () => onEdit(user),
                        icon: const Icon(Icons.edit_outlined),
                        tooltip: arabic ? 'تحرير' : 'Edit',
                      ),
                      Switch(
                        value: active,
                        onChanged: busy || self
                            ? null
                            : (value) => onToggle(user, value),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            color: Theme.of(context).colorScheme.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                arabic
                    ? 'تنبيه: هؤلاء المستخدمون محليون لهذا الجهاز فقط. لا يملك المستخدم حساباً سحابياً تلقائياً ولا تتم مزامنة هذه البيانات.'
                    : 'Notice: these users are local to this device. They do not automatically have cloud accounts and are not synchronized.',
              ),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: companyId,
            decoration: InputDecoration(
              labelText: arabic ? 'الشركة المختارة' : 'Selected company',
            ),
            items: [
              for (final company in companies)
                DropdownMenuItem(
                  value: company['id'].toString(),
                  child: Text(
                    (arabic
                            ? company['name_ar']
                            : company['name_en'] ??
                                  company['name_ar'] ??
                                  company['id'])
                        .toString(),
                  ),
                ),
            ],
            onChanged: canChangeCompany
                ? (value) {
                    if (value != null) onCompanyChanged(value);
                  }
                : null,
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: busy ? null : onAdd,
            icon: const Icon(Icons.person_add_alt_1),
            label: Text(arabic ? 'إضافة مستخدم' : 'Add user'),
          ),
          users,
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );
}

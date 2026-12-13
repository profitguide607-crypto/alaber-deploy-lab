import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';
import 'local_user_admin_repository.dart';
import '../../core/authorization/access_registry.dart';

Future<Map<String, dynamic>?> showLocalUserEditor(
  BuildContext context, {
  required Map<String, dynamic>? user,
  required Set<String> initialPermissions,
  required Future<void> Function(Map<String, dynamic> input) onSave,
}) async {
  final strings = context.strings;
  final deviceCustomer =
      user?['id']?.toString().startsWith('local-account:') == true;
  final allowedPermissions = localUserPermissions.where(
    (p) => !deviceCustomer || deviceCustomerPermissionCeiling.contains(p),
  );
  final email = TextEditingController(text: user?['email']?.toString() ?? '');
  final name = TextEditingController(
    text: user?['display_name']?.toString() ?? '',
  );
  final password = TextEditingController();
  final formKey = GlobalKey<FormState>();
  final permissions = {...initialPermissions};
  String? roleLabel = user?['role_label']?.toString();
  bool saving = false;
  String? saveError;
  try {
    return await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => PopScope<Object?>(
          canPop: !saving,
          child: AbsorbPointer(
            absorbing: saving,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                MediaQuery.viewInsetsOf(context).bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        user == null ? strings.addUser : strings.editUser,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      if (saving) const LinearProgressIndicator(),
                      if (saveError != null)
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            saveError!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      const SizedBox(height: 16),
                      if (deviceCustomer)
                        const Text(
                          'حساب عميل: صلاحيات الشراء والخدمات الشخصية فقط؛ لا صلاحيات إدارية أو مالية.',
                        ),
                      if (!deviceCustomer)
                        DropdownButtonFormField<String>(
                          initialValue:
                              staffRoleTemplates.containsKey(roleLabel)
                              ? roleLabel
                              : null,
                          decoration: const InputDecoration(
                            labelText: 'قالب الدور',
                          ),
                          items: [
                            for (final role in staffRoleTemplates.keys)
                              DropdownMenuItem(value: role, child: Text(role)),
                          ],
                          onChanged: (role) => setSheetState(() {
                            roleLabel = role;
                            permissions
                              ..clear()
                              ..addAll(staffRoleTemplates[role] ?? []);
                          }),
                        ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: email,
                        enabled: user == null,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(labelText: strings.email),
                        validator: (value) {
                          if (deviceCustomer) return null;
                          if (value == null ||
                              !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                  .hasMatch(value.trim())) {
                            return strings.invalidEmail;
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: name,
                        decoration: InputDecoration(labelText: strings.name),
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                            ? strings.nameRequired
                            : null,
                      ),
                      const SizedBox(height: 12),
                      if (!deviceCustomer)
                        TextFormField(
                          controller: password,
                          obscureText: true,
                          decoration: InputDecoration(
                            labelText: user == null
                                ? strings.password
                                : strings.newPasswordOptional,
                          ),
                          validator: (value) =>
                              user == null &&
                                  (value == null || value.length < 8)
                              ? strings.passwordTooShort
                              : null,
                        ),
                      const SizedBox(height: 16),
                      Text(
                        strings.screenPermissions,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      for (final permission in allowedPermissions.where(
                        (item) => item.startsWith('screen:'),
                      ))
                        CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          value: permissions.contains(permission),
                          title: Text(strings.permissionLabel(permission)),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(strings.permissionDescription(permission)),
                            ],
                          ),
                          onChanged: (value) => setSheetState(() {
                            if (value == true) {
                              permissions.add(permission);
                            } else {
                              permissions.remove(permission);
                            }
                          }),
                        ),
                      const SizedBox(height: 8),
                      Text(
                        strings.servicePermissions,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      for (final permission in allowedPermissions.where(
                        (item) => !item.startsWith('screen:'),
                      ))
                        CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          value: permissions.contains(permission),
                          title: Text(strings.permissionLabel(permission)),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(strings.permissionDescription(permission)),
                            ],
                          ),
                          onChanged: (value) => setSheetState(() {
                            if (value == true) {
                              permissions.add(permission);
                            } else {
                              permissions.remove(permission);
                            }
                          }),
                        ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.pop(sheetContext),
                              child: Text(strings.cancel),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton(
                              onPressed: saving
                                  ? null
                                  : () async {
                                      if (!(formKey.currentState?.validate() ??
                                          false)) {
                                        return;
                                      }
                                      final input = <String, dynamic>{
                                        'email': email.text.trim(),
                                        'name': name.text.trim(),
                                        'password': password.text,
                                        'permissions': permissions.toList(),
                                        'role_label': roleLabel,
                                      };
                                      setSheetState(() {
                                        saving = true;
                                        saveError = null;
                                      });
                                      try {
                                        await onSave(input);
                                        if (sheetContext.mounted) {
                                          Navigator.pop(sheetContext, input);
                                        }
                                      } catch (_) {
                                        if (sheetContext.mounted) {
                                          setSheetState(() {
                                            saving = false;
                                            // Never include passwords, input maps, or raw
                                            // repository exceptions in status messages.
                                            saveError = strings.isArabic
                                                ? 'لم يُعتمد الحفظ؛ راجع الصلاحيات والسياق والبيانات. بقيت المدخلات دون إغلاق.'
                                                : 'Save was not confirmed. Review authorization, context and input. The editor remains open.';
                                          });
                                        }
                                      }
                                    },
                              child: Text(
                                saving
                                    ? (strings.isArabic
                                          ? 'جارٍ الحفظ…'
                                          : 'Saving…')
                                    : strings.saveLocally,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  } finally {
    // Do not dispose controllers while the sheet exit animation uses them.
    await Future<void>.delayed(const Duration(milliseconds: 250));
    email.dispose();
    name.dispose();
    password.dispose();
  }
}

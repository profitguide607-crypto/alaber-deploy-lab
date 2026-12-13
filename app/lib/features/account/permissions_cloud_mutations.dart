part of 'permissions_screen.dart';

mixin _PermissionsCloudMutations on ConsumerState<PermissionsScreen> {
  bool get _busy;
  set _busy(bool value);
  void _refreshUsers();
  Map<String, dynamic>? _scope(Map<String, dynamic>? user, String companyId);
  void _notice(String message, {bool error = false});

  Future<void> _grantCloudMembership(String companyId) async {
    final strings = context.strings;
    var enteredEmail = '';
    final formKey = GlobalKey<FormState>();
    final email = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.grantMembershipTitle),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(strings.membershipEmailHelp),
              const SizedBox(height: 12),
              TextFormField(
                autofocus: true,
                keyboardType: TextInputType.emailAddress,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(labelText: strings.email),
                onChanged: (value) => enteredEmail = value,
                validator: (value) {
                  final normalized = CompanyAdminRepository.normalizeEmail(
                    value ?? '',
                  );
                  return CompanyAdminRepository.isValidEmail(normalized)
                      ? null
                      : strings.invalidEmail;
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(strings.cancel),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() != true) return;
              Navigator.pop(
                dialogContext,
                CompanyAdminRepository.normalizeEmail(enteredEmail),
              );
            },
            child: Text(strings.grantMembership),
          ),
        ],
      ),
    );
    if (email == null || !mounted) return;
    await _runCloudMutation(() async {
      await ref
          .read(companyAdminRepositoryProvider)
          .grantMembership(companyId, email);
      _refreshUsers();
    }, strings.membershipGranted);
  }

  Future<void> _revokeCloudMembership(
    String companyId,
    Map<String, dynamic> user,
  ) async {
    final strings = context.strings;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.revokeMembership),
        content: Text(strings.confirmRevokeMembership),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(strings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(strings.revokeMembership),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _runCloudMutation(() async {
      await ref
          .read(companyAdminRepositoryProvider)
          .revokeMembership(companyId, user['id'].toString());
      _refreshUsers();
    }, strings.membershipRevoked);
  }

  Future<void> _assignCloudRole(
    String companyId,
    Map<String, dynamic> user,
  ) async {
    final companyScope = _scope(user, companyId);
    final assigned = (companyScope?['roles'] as List? ?? const [])
        .map((value) => value.toString())
        .toSet();
    final available =
        cloudAssignableRoles.where((role) => !assigned.contains(role)).toList()
          ..sort();
    if (available.isEmpty) return;
    final strings = context.strings;
    final role = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: Text(strings.addRole),
        children: [
          for (final option in available)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialogContext, option),
              child: Semantics(
                button: true,
                child: Text(strings.roleLabel(option)),
              ),
            ),
        ],
      ),
    );
    if (role == null || !mounted) return;
    await _runCloudMutation(() async {
      await ref
          .read(companyAdminRepositoryProvider)
          .assignRole(companyId, user['id'].toString(), role);
      _refreshUsers();
    }, strings.roleAssigned);
  }

  bool Function() _roleConsent(String companyId) {
    final actor = ref.read(sessionProvider).asData?.value;
    final selected = ref.read(selectedCompanyProvider);
    final warehouse = ref.read(selectedWarehouseProvider);
    final settings = ref.read(networkSettingsProvider);
    return () =>
        mounted &&
        identical(ref.read(sessionProvider).asData?.value, actor) &&
        ref.read(selectedCompanyProvider) == selected &&
        ref.read(selectedWarehouseProvider) == warehouse &&
        identical(ref.read(networkSettingsProvider), settings) &&
        actor != null &&
        actor.isActive &&
        !actor.isGuest &&
        !actor.isLocalOnly &&
        !actor.mustChangePassword &&
        actor.hasPermissionFor(companyId, 'companies:manage') &&
        actor.hasPermissionFor(companyId, 'users:manage');
  }

  Future<void> _removeCloudRole(
    String companyId,
    Map<String, dynamic> user,
    String role,
  ) async {
    final strings = context.strings;
    final current = _roleConsent(companyId);
    final targetUserId = user['id'].toString();
    if (!current()) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.removeRole),
        content: Text(
          '${strings.confirmRemoveRole}\n${strings.roleLabel(role)}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(strings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(strings.removeRole),
          ),
        ],
      ),
    );
    if (confirmed != true || !current()) return;
    await _runCloudMutation(
      () async {
        if (!current()) return;
        await ref
            .read(companyAdminRepositoryProvider)
            .removeRole(companyId, targetUserId, role);
        if (current()) _refreshUsers();
      },
      strings.roleRemoved,
      isCurrent: current,
    );
  }

  Future<void> _runCloudMutation(
    Future<void> Function() action,
    String success, {
    bool Function()? isCurrent,
  }) async {
    bool current() => mounted && (isCurrent?.call() ?? true);
    if (_busy || !current()) return;
    setState(() => _busy = true);
    try {
      await action();
      if (current()) _notice(success);
    } catch (error) {
      if (mounted && current()) {
        _notice(_cloudMutationError(error, context.strings), error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _cloudMutationError(Object error, AppStrings strings) {
    if (error is DioException) {
      final status = error.response?.statusCode;
      if (status == 401) return strings.cloudMembersUnauthorized;
      if (status == 403) return strings.cloudMutationForbidden;
      if (status == 400) return strings.cloudMutationBadRequest;
      if (status == 404) return strings.cloudMutationNotFound;
      if (status == 409) return strings.cloudMutationConflict;
      if (status != null && status >= 500) {
        return strings.cloudMutationServerError;
      }
      if (error.response == null ||
          error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout) {
        return strings.cloudMembersNetworkError;
      }
    }
    return strings.cloudMutationFailed;
  }
}

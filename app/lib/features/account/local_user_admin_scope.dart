part of 'local_user_admin_repository.dart';

extension _LocalUserAdminScope on _LocalUserAdminImplementation {
  bool _ownerAllowed(String companyId) {
    try {
      final user = _ref.read(sessionProvider).asData?.value;
      final database = _ref.read(localDatabaseProvider).asData?.value;
      if (user == null ||
          !user.isWorkspaceOwner ||
          !user.isActive ||
          user.mustChangePassword ||
          _ref.read(selectedCompanyProvider) != companyId ||
          database == null ||
          database.isClosed ||
          database.isMaintenanceActive) {
        return false;
      }
      final store = LocalEntityStore(database);
      final fresh = store.get('session_user', user.id);
      final persisted = database.syncMetadata('local_session_user_id');
      final company = store.get('company', companyId);
      return fresh != null &&
          fresh['is_local_admin'] == true &&
          fresh['is_guest'] != true &&
          fresh['is_active'] != false &&
          fresh['is_active'] != 0 &&
          fresh['must_change_password'] != true &&
          (persisted == null || persisted.isEmpty || persisted == user.id) &&
          company != null &&
          company['is_active'] != false &&
          company['is_active'] != 0;
    } catch (_) {
      return false;
    }
  }

  Future<T> _adminWork<T>(String companyId, Future<T> Function() work) =>
      runRepositoryWork(_ref, work, isAllowed: () => _ownerAllowed(companyId));

  Future<_AuthorizedContext> _authorizedContext(String companyId) async {
    if (companyId.trim().isEmpty) throw StateError('company_required');
    final database = await _ref.read(localDatabaseProvider.future);
    if (!_ownerAllowed(companyId)) throw StateError('permission_denied');
    final store = LocalEntityStore(database);
    final actor = store.get(
      'session_user',
      _ref.read(sessionProvider).asData!.value!.id,
    )!;
    return _AuthorizedContext(
      store,
      actor,
      jsonEncode(actor),
      companyId,
      database.networkFenceToken,
    );
  }

  void _assertAuthorizedContext(_AuthorizedContext context, String companyId) {
    final database = context.store.database;
    final actor = context.store.get(
      'session_user',
      context.actor['id'].toString(),
    );
    if (!_ownerAllowed(companyId) ||
        context.companyId != companyId ||
        !identical(database.networkFenceToken, context.fence) ||
        !identical(_ref.read(localDatabaseProvider).asData?.value, database) ||
        jsonEncode(actor) != context.actorSnapshot) {
      throw LocalWriteBlocked('local_user_admin_context_changed');
    }
  }

  Future<String> _stagePassword(
    _AuthorizedContext context,
    String id,
    String password,
  ) => _ref
      .read(localAuthServiceProvider)
      .stagePassword(
        id,
        password,
        assertCurrent: () =>
            _assertAuthorizedContext(context, context.companyId),
      );

  void _assertUniqueEmail(
    LocalEntityStore store,
    String email, {
    String? exceptId,
  }) {
    if (email.isEmpty) return;
    if (store
        .list('session_user')
        .any(
          (row) =>
              row['id'] != exceptId &&
              [
                row['email'],
                row['identifier'],
                row['login_identifier'],
              ].any((value) => value?.toString().trim().toLowerCase() == email),
        )) {
      throw StateError('email_already_exists');
    }
  }
}

class LocalUserAdminRepository extends _LocalUserAdminImplementation {
  LocalUserAdminRepository(super.ref);
  @override
  Future<List<Map<String, dynamic>>> listForCompany(String companyId) =>
      _adminWork(companyId, () => super.listForCompany(companyId));
  @override
  Future<Map<String, dynamic>> create({
    required String companyId,
    required String email,
    required String displayName,
    required String password,
    List<String> permissions = const [],
    String? roleLabel,
  }) {
    final selected = List<String>.unmodifiable(permissions);
    return _adminWork(
      companyId,
      () => super.create(
        companyId: companyId,
        email: email,
        displayName: displayName,
        password: password,
        permissions: selected,
        roleLabel: roleLabel,
      ),
    );
  }

  @override
  Future<Map<String, dynamic>> update({
    required String companyId,
    required String userId,
    String? email,
    String? displayName,
    String? password,
    List<String>? permissions,
    String? roleLabel,
    bool? isActive,
  }) {
    final selected = permissions == null
        ? null
        : List<String>.unmodifiable(permissions);
    return _adminWork(
      companyId,
      () => super.update(
        companyId: companyId,
        userId: userId,
        email: email,
        displayName: displayName,
        password: password,
        permissions: selected,
        roleLabel: roleLabel,
        isActive: isActive,
      ),
    );
  }

  @override
  Future<Map<String, dynamic>> setActive({
    required String companyId,
    required String userId,
    required bool isActive,
  }) => _adminWork(
    companyId,
    () => super.setActive(
      companyId: companyId,
      userId: userId,
      isActive: isActive,
    ),
  );
}

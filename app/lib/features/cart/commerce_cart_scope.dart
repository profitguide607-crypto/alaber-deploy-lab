part of 'commerce_repository.dart';

final _checkoutClaims = Expando<Set<String>>('checkout-context-claims');

extension CommerceCartScope on CommerceRepository {
  SessionUser? _freshCartActor() {
    final session = _ref.read(sessionProvider).asData?.value;
    final database = _ref.read(localDatabaseProvider).asData?.value;
    if (session == null || database == null || database.isClosed) return null;
    final store = LocalEntityStore(database);
    if (session.isGuest) {
      final visitor = VisitorIdentity(store).session();
      return visitor.id == session.id ? visitor : null;
    }
    if (!session.isLocalOnly) return session;
    final saved = store.get('session_user', session.id);
    if (saved == null || saved['id'] != session.id || saved['is_active'] == 0) {
      return null;
    }
    final active = database.syncMetadata('local_session_user_id');
    if (active != null && active.isNotEmpty && active != session.id) {
      return null;
    }
    return SessionUser.fromJson(saved);
  }

  Future<T> _cartWork<T>(
    Future<T> Function() work, {
    required bool write,
    bool checkout = false,
    String? companyId,
    String? warehouseId,
  }) {
    bool allowed() {
      final user = _freshCartActor();
      final company = _ref.read(selectedCompanyProvider);
      final warehouse = _ref.read(selectedWarehouseProvider);
      if (user == null ||
          !user.isActive ||
          user.mustChangePassword ||
          company == null ||
          (companyId != null && companyId != company) ||
          (warehouseId != null && warehouseId != warehouse)) {
        return false;
      }
      final cachedCompany = LocalEntityStore(
        _ref.read(localDatabaseProvider).asData!.value,
      ).get('company', company);
      if (cachedCompany?['is_active'] == false ||
          cachedCompany?['is_active'] == 0) {
        return false;
      }
      final capability = write
          ? (user.isGuest ? 'orders:create' : 'orders:write')
          : 'orders:read';
      return user.hasPermissionFor(company, capability) &&
          (!user.isGuest || user.hasPermissionFor(company, 'screen:cart'));
    }

    // The database may still be opening: the shared guard rechecks allowed before executing any work.
    final warehouse = _ref.read(selectedWarehouseProvider);
    return runRepositoryWork(
      _ref,
      () => checkout ? _withCheckoutClaim(work) : work(),
      isAllowed: () =>
          _ref.read(selectedWarehouseProvider) == warehouse && allowed(),
    );
  }

  Future<T> _withCheckoutClaim<T>(Future<T> Function() work) async {
    final database = _ref.read(localDatabaseProvider).asData!.value;
    final claims = _checkoutClaims[database] ??= <String>{};
    final key = _scope(LocalEntityStore(database));
    if (!claims.add(key)) throw StateError('checkout_already_in_progress');
    try {
      return await work();
    } finally {
      claims.remove(key);
    }
  }

  void _validateCartInput(String id, int quantity, {bool remote = true}) {
    if (id.isEmpty ||
        id.trim() != id ||
        id.length > 80 ||
        quantity < 1 ||
        (remote && quantity > 100)) {
      throw StateError('cart_input_invalid');
    }
  }

  void _validateCartResponse(List<Map<String, dynamic>> rows) {
    final company = _ref.read(selectedCompanyProvider);
    final warehouse = _ref.read(selectedWarehouseProvider);
    final actor = _ref.read(sessionProvider).asData?.value?.id;
    final ids = <String>{};
    for (final row in rows) {
      final id = row['variant_id'] ?? row['variantId'];
      final count = row['quantity'];
      if (id is! String ||
          id.isEmpty ||
          !ids.add(id) ||
          count is! int ||
          count < 1 ||
          (row['company_id'] ?? row['companyId']) != company ||
          (row['warehouse_id'] ?? row['warehouseId']) != warehouse ||
          [
            row['user_id'],
            row['owner_account_id'],
          ].any((v) => v != null && v != actor)) {
        throw const FormatException('cart_response_scope_or_shape_mismatch');
      }
    }
  }
}

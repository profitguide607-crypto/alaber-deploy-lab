import '../../features/auth/auth_repository.dart';

/// Single source of truth for client-side visibility.
/// The API remains authoritative and must repeat every check server-side.
///
/// Administrative routes are tenant scoped unless explicitly marked as
/// device scoped. Never use a permission from another company to make a
/// route visible for the active company.
class PermissionPolicy {
  const PermissionPolicy._();

  static const administrativeAliases = <String, String>{
    '/catalog-editor': '/admin/catalog',
    '/product-types': '/admin/catalog',
    '/store-reports': '/admin/reports',
    '/account/permissions': '/admin/users',
  };

  /// Used by route coverage CI: unregistered admin routes fail the test and fail closed.
  static bool isRegisteredAdministrativeRoute(String path) =>
      _routeKey(_path(path)) != null ||
      const ['/admin/companies', '/admin/local-data'].contains(_path(path)) ||
      administrativeAliases.containsKey(_path(path));

  static bool isCompanyScopedRoute(String path) {
    return _routeKey(_path(path)) != null;
  }

  /// Resolves an explicit deep-link company first, then the current selection.
  /// A role is inferred only when exactly one company remains; permissions
  /// from an arbitrary company are never used as a fallback.
  static String? resolveCompanyId(
    SessionUser? user, {
    String? requestedCompanyId,
    String? selectedCompanyId,
    Iterable<String>? availableCompanyIds,
  }) {
    final requested = _nonEmpty(requestedCompanyId);
    if (requested != null) return requested;
    final selected = _nonEmpty(selectedCompanyId);
    if (selected != null) return selected;
    if (user == null) return null;
    final available = availableCompanyIds?.map((id) => id.trim()).toSet();
    final scoped = user.companyRoles.keys
        .where((id) => available == null || available.contains(id))
        .toList();
    return scoped.length == 1 ? scoped.single : null;
  }

  /// Checks an admin route against one company scope.
  /// When supplied, `availableCompanyIds` is authoritative: a missing
  /// company is denied rather than falling back to another company.
  static bool route(
    SessionUser? user,
    String path, {
    String? companyId,
    Iterable<String>? availableCompanyIds,
  }) {
    if (user == null || !user.isActive) return false;
    // مالك الجهاز المحلي (is_local_admin) يملك كل مسارات الإدارة في
    // نسخته المحلية؛ لا يجوز أن يُمنع بحجة غياب صلاحية في شركة أخرى.
    final normalized = administrativeAliases[_path(path)] ?? _path(path);
    if (user.isCustomerAccount &&
        (normalized == '/admin' ||
            normalized.startsWith('/admin/') ||
            normalized == '/account/network-settings')) {
      return false;
    }
    if (user.isGuest && normalized.startsWith('/admin/')) return false;
    if (normalized.startsWith('/admin/') &&
        !isRegisteredAdministrativeRoute(normalized)) {
      return false;
    }
    if (normalized == '/admin/users' &&
        user.isLocalOnly &&
        !user.isWorkspaceOwner) {
      return false;
    }
    // مالك الجهاز المحلي يملك كل المسارات الإدارية في نسخته المحلية…
    // لكن عزل الشركات لا يُلغى: شركة خارج نطاقه المتاح تبقى ممنوعة.
    if (user.isLocalAdmin && user.isLocalOnly) {
      final adminScopeId = _nonEmpty(companyId);
      if (adminScopeId == null) return true;
      if (availableCompanyIds != null &&
          !availableCompanyIds
              .map((value) => value.trim())
              .contains(adminScopeId)) {
        return false;
      }
      return true;
    }

    // Workspace creation and local data management are device-scoped. User
    // administration is available to a local owner or a scoped company admin.
    if (normalized == '/admin/companies' || normalized == '/admin/local-data') {
      return user.isLocalAdmin && user.isLocalOnly;
    }
    if (normalized == '/admin/users' && user.isLocalAdmin && user.isLocalOnly) {
      return true;
    }
    final routeKey = _routeKey(normalized);
    // Fail closed for every administrative URL. A newly added or mistyped
    // /admin route must be registered below before it becomes reachable.
    if (routeKey == null) {
      return normalized != '/admin' && !normalized.startsWith('/admin/');
    }

    final id = _nonEmpty(companyId);
    if (id == null || !user.companyRoles.containsKey(id)) return false;
    if (availableCompanyIds != null &&
        !availableCompanyIds.map((value) => value.trim()).contains(id)) {
      return false;
    }
    final permissions = user.companyRoles[id]!.permissions.toSet();
    if (routeKey == '/admin/users') {
      return permissions.contains('screen:permissions') &&
          permissions.contains('companies:manage');
    }
    if (routeKey == '/admin/order-management') {
      return permissions.contains('screen:order-management');
    }
    if (routeKey == '/admin/order-approvals') {
      return permissions.contains('screen:approvals');
    }
    if (routeKey == '/admin/settlements') {
      return permissions.contains('payments:write') &&
          permissions.contains('screen:customer-credit');
    }
    if (routeKey == '/admin/catalog') {
      return permissions.contains('catalog:write');
    }
    if (routeKey == '/admin/inventory') {
      return permissions.contains('inventory:write') ||
          permissions.contains('companies:manage') ||
          permissions.contains('reports:read');
    }
    if (routeKey == '/admin/purchasing') {
      return permissions.contains('purchasing:write');
    }
    if (routeKey == '/admin/reports') {
      return permissions.contains('reports:read');
    }
    if (routeKey == '/admin/cost-centers' ||
        routeKey == '/admin/company-profile' ||
        routeKey == '/admin/storefront' ||
        routeKey == '/admin/tax-policy' ||
        routeKey == '/admin/currencies' ||
        routeKey == '/admin/connect') {
      return permissions.contains('companies:manage');
    }
    if (routeKey == '/admin/accounts' ||
        routeKey == '/admin/accounts-hub' ||
        routeKey == '/admin/customers') {
      return permissions.contains('accounting:read');
    }
    if (routeKey == '/admin/banks') {
      return permissions.contains('accounting:read') &&
          permissions.contains('companies:manage');
    }
    if (routeKey == '/admin/journals') {
      return permissions.contains('accounting:read');
    }
    if (routeKey == '/admin/receipt-vouchers') {
      return permissions.contains('accounting:read') &&
          permissions.contains('payments:write');
    }
    if (routeKey == '/admin/payment-vouchers') {
      return permissions.contains('accounting:read') &&
          permissions.contains('payments:write');
    }
    if (routeKey == '/admin/reports/visitors' ||
        routeKey == '/admin/reports/merchants' ||
        routeKey == '/admin/reports/customers') {
      return permissions.contains('reports:read') ||
          permissions.contains('accounting:read');
    }
    if (routeKey == '/admin/manual-journal') {
      return permissions.contains('accounting:read') &&
          permissions.contains('accounting:write');
    }
    if (routeKey == '/admin/delivery-partners') {
      return permissions.contains('companies:manage') &&
          permissions.contains('accounting:read');
    }
    if (routeKey == '/admin/delivery-categories') {
      return permissions.contains('companies:manage');
    }
    if (routeKey == '/admin/collections') {
      return permissions.contains('accounting:read') &&
          permissions.contains('payments:write');
    }
    if (routeKey == '/admin/manual-sales') {
      return permissions.contains('accounting:write');
    }
    if (routeKey == '/admin/marketplace') {
      return permissions.contains('marketplace:manage');
    }
    return false;
  }

  /// Checks visibility and entry for customer-facing screens. The API remains
  /// authoritative; this policy also removes inaccessible screens from UI.
  static bool screen(
    SessionUser? user,
    String path, {
    String? companyId,
    Iterable<String>? availableCompanyIds,
  }) {
    if (user == null || !user.isActive) return false;
    final normalized = administrativeAliases[_path(path)] ?? _path(path);
    if (user.isCustomerAccount &&
        (normalized == '/admin' ||
            normalized.startsWith('/admin/') ||
            normalized == '/account/network-settings')) {
      return false;
    }
    if (user.isGuest &&
        (normalized.startsWith('/admin/') ||
            normalized == '/change-password' ||
            normalized == '/account/network-settings' ||
            normalized == '/account/sessions')) {
      return false;
    }
    if (normalized == '/messages' || normalized == '/assistant') {
      final id = _screenCompanyId(user, companyId, availableCompanyIds);
      if (id == null || user.mustChangePassword) return false;
      final code = normalized == '/messages'
          ? 'screen:chat'
          : 'screen:assistant';
      return user.isWorkspaceOwner || user.hasPermissionFor(id, code);
    }
    if (user.isWorkspaceOwner && !normalized.startsWith('/admin/')) return true;
    if (normalized.startsWith('/admin/')) {
      return route(
        user,
        normalized,
        companyId: companyId,
        availableCompanyIds: availableCompanyIds,
      );
    }
    if (normalized == '/account/permissions') {
      return route(
        user,
        '/admin/users',
        companyId: companyId,
        availableCompanyIds: availableCompanyIds,
      );
    }
    if (user.isGuest) {
      final id = _screenCompanyId(user, companyId, availableCompanyIds);
      if (id == null) return false;
      final required = normalized == '/cart'
          ? 'orders:read'
          : normalized == '/orders' || normalized.startsWith('/orders/')
          ? 'orders:read'
          : normalized == '/account'
          ? 'screen:account'
          : normalized == '/notifications'
          ? 'screen:notifications'
          : 'catalog:read';
      final screenPermission = normalized == '/cart'
          ? 'screen:cart'
          : normalized == '/orders' || normalized.startsWith('/orders/')
          ? 'screen:orders'
          : normalized == '/account'
          ? 'screen:account'
          : normalized == '/notifications'
          ? 'screen:notifications'
          : 'screen:catalog';
      return user.hasPermissionFor(id, required) &&
          user.hasPermissionFor(id, screenPermission);
    }
    if (normalized == '/account' ||
        normalized.startsWith('/account/') ||
        normalized == '/notifications' ||
        normalized == '/change-password') {
      return true;
    }

    String? requiredPermission;
    if (normalized == '/catalog' ||
        normalized == '/categories' ||
        normalized.startsWith('/product/')) {
      requiredPermission = 'catalog:read';
    } else if (normalized == '/cart') {
      requiredPermission = 'orders:read';
    } else if (normalized == '/orders' || normalized.startsWith('/orders/')) {
      final id = _screenCompanyId(user, companyId, availableCompanyIds);
      if (id == null) return false;
      final permissions = user.companyRoles[id]?.permissions.toSet() ?? {};
      return permissions.contains('orders:read') ||
          permissions.contains('orders:read:any') ||
          permissions.contains('orders:write');
    } else {
      return true;
    }

    final id = _screenCompanyId(user, companyId, availableCompanyIds);
    if (id == null) return false;
    final permissions = user.companyRoles[id]?.permissions.toSet() ?? {};
    return permissions.contains(requiredPermission) ||
        (requiredPermission == 'orders:read' &&
            permissions.contains('orders:write')) ||
        (requiredPermission == 'catalog:read' &&
            permissions.contains('catalog:write'));
  }

  static String? _screenCompanyId(
    SessionUser user,
    String? companyId,
    Iterable<String>? availableCompanyIds,
  ) {
    final id = _nonEmpty(companyId);
    if (id != null) {
      if (!user.companyRoles.containsKey(id)) return null;
      if (availableCompanyIds != null &&
          !availableCompanyIds.map((value) => value.trim()).contains(id)) {
        return null;
      }
      return id;
    }
    final available = availableCompanyIds?.map((value) => value.trim()).toSet();
    final scoped = user.companyRoles.keys
        .where((key) => available == null || available.contains(key))
        .toList();
    return scoped.length == 1 ? scoped.single : null;
  }

  static String _path(String value) => Uri.tryParse(value)?.path ?? value;

  static String? _routeKey(String path) {
    const routes = [
      '/admin/order-management',
      '/admin/order-approvals',
      '/admin/settlements',
      '/admin/users',
      '/admin/company-profile',
      '/admin/storefront',
      '/admin/tax-policy',
      '/admin/currencies',
      '/admin/connect',
      '/admin/catalog',
      '/admin/inventory',
      '/admin/purchasing',
      '/admin/reports',
      '/admin/customers',
      '/admin/banks',
      '/admin/collections',
      '/admin/journals',
      '/admin/receipt-vouchers',
      '/admin/payment-vouchers',
      '/admin/manual-journal',
      '/admin/delivery-partners',
      '/admin/delivery-categories',
      '/admin/manual-sales',
      '/admin/accounts',
      '/admin/accounts-hub',
      '/admin/cost-centers',
      '/admin/marketplace',
    ];
    for (final route in routes) {
      if (path == route || path.startsWith('$route/')) return route;
    }
    return null;
  }

  static String? _nonEmpty(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }
}

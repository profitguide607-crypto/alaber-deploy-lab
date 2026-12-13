import '../auth/auth_repository.dart';

/// Null company means a query union, never a permission grant.
bool catalogCompanyReadable(SessionUser? user, String? company) =>
    user != null &&
    user.isActive &&
    !user.mustChangePassword &&
    company != null &&
    company.isNotEmpty &&
    (user.isWorkspaceOwner || user.hasPermissionFor(company, 'catalog:read'));

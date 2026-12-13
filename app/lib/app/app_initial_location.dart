part of 'app.dart';

String? _previousMainSection;

String _mainSection(String path) {
  if (path == '/categories') return '/categories';
  if (path.startsWith('/orders')) return '/orders';
  if (path == '/about' ||
      path.startsWith('/account') ||
      path.startsWith('/admin/')) {
    return '/account';
  }
  return '/catalog';
}

/// Preserves browser deep links on a cold load. Without this, GoRouter always
/// started at `/loading`, discarded the requested route and fell back to the
/// store, so a bookmarked admin page could never be opened directly.
/// Cached once per process. The first navigation rewrites the browser fragment,
/// so re-reading it later would lose the original deep link entirely.
String? _coldDeepLinkCache;

String coldDeepLink() => _coldDeepLinkCache ??= resolveInitialLocation();

String resolveInitialLocation() => resolveInitialLocationFor(
      isWeb: kIsWeb,
      fragment: Uri.base.fragment,
      storedHash: readAndClearColdHash(),
    );

bool _isReusableNext(String next) {
  if (next.startsWith('//') || next.startsWith('http')) return false;
  final path = Uri.parse(next).path;
  return path != '/' &&
      path != '/loading' &&
      path != '/sign-in' &&
      path != '/change-password';
}

bool _allowAdminRoute(
  Ref ref,
  SessionUser? user,
  GoRouterState state,
  String? selectedCompanyId,
  Iterable<String>? availableCompanyIds,
) {
  final path = state.matchedLocation;
  if (!PermissionPolicy.isCompanyScopedRoute(path)) {
    return PermissionPolicy.route(
      user,
      path,
      availableCompanyIds: availableCompanyIds,
    );
  }
  final requestedCompanyId = state.uri.queryParameters['companyId'];
  final companyId = PermissionPolicy.resolveCompanyId(
    user,
    requestedCompanyId: requestedCompanyId,
    selectedCompanyId: selectedCompanyId,
    availableCompanyIds: availableCompanyIds,
  );
  final allowed = PermissionPolicy.route(
    user,
    path,
    companyId: companyId,
    availableCompanyIds: availableCompanyIds,
  );
  if (allowed && companyId != null && selectedCompanyId != companyId) {
    // The query parameter is the deep-link's tenant context. Persisting it as
    // the active context prevents the destination screen from reading a
    // different company's data after the redirect has passed.
    ref.read(selectedCompanyProvider.notifier).select(companyId);
  }
  return allowed;
}

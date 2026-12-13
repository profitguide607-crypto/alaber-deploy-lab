import 'package:country_picker/country_picker.dart';
import 'cold_hash_store.dart';
import 'startup_location_policy.dart';

import '../modules/messaging/presentation/messaging_screen.dart';
import 'preview_notice.dart';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../features/account/account_personalization.dart';
import '../features/account/company_admin_repository.dart';
import '../features/account/product_about_screen.dart';
import '../features/account/product_license_screen.dart';
import '../features/catalog/storefront_admin_screen.dart';

import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/routing/app_preferences.dart';
import '../core/routing/responsive_shell.dart';
import '../core/routing/unsaved_changes_guard.dart';
import '../core/session/session_providers.dart';
import '../core/authorization/permission_policy.dart';
import '../core/sync/sync_providers.dart';
import '../core/sync/sync_change_watch_provider.dart';
import '../core/networking/native_host_provider.dart';
import '../core/theme/app_theme.dart';
import '../features/orders/order_desk_screens.dart';
import '../core/theme/theme_preferences.dart';
import '../features/auth/sign_in_screen.dart';
import '../features/auth/change_password_screen.dart';
import '../features/auth/sessions_screen.dart';
import '../features/auth/auth_repository.dart';
import '../features/cart/cart_screen.dart';
import '../features/catalog/product_detail_screen.dart';
import '../features/catalog/catalog_hub_screen.dart';
import '../features/store_engine/store_reports_screen.dart';
import '../features/catalog/inventory_admin_screen.dart';
import '../features/catalog/store_screen.dart';
import '../features/catalog/store_favorites_screen.dart';
import '../features/catalog/catalog_repository.dart';
import '../features/catalog/catalog_categories_screen.dart';
import '../features/auth/unified_registration_screen.dart';
import '../features/shipping/shipment_tracking_screen.dart';
import '../features/reports/financial_reports_screen.dart';
import '../features/reports/reports_hub_screen.dart';
import '../features/reports/cost_center_admin_screen.dart';
import '../features/orders/account_screen.dart';
import '../features/account/network_settings_screen.dart';
import '../features/account/company_profile_screen.dart';
import '../features/account/company_admin_screen.dart';
import '../features/account/currency_settings_screen.dart';
import '../features/account/local_data_management_screen.dart';
import '../features/account/permissions_screen.dart';
import '../features/account/tax_policy_screen.dart';
import '../features/orders/orders_screen.dart';
import '../features/orders/customer_statement_screen.dart';
import '../features/accounting/bank_accounts_screen.dart';
import '../features/accounting/customer_collections_screen.dart';
import '../features/accounting/manual_sales_screen.dart';
import '../features/accounting/chart_of_accounts_screen.dart';
import '../features/accounting/journal_entries_screen.dart';
import '../features/accounting/payment_voucher_screen.dart';
import '../features/accounting/manual_journal_screen.dart';
import '../features/accounting/accounts_hub_screen.dart';
import '../features/customers/customer_reports_screens.dart';
import '../features/accounting/receipt_voucher_screen.dart';
import '../features/shipping/delivery_categories_screen.dart';
import '../features/shipping/local_partner_routes.dart';
import '../features/purchasing/purchasing_screen.dart';
import '../features/purchasing/purchase_invoice_detail_screen.dart';
import '../features/purchasing/purchase_invoice_screen.dart';
import '../features/marketplace/marketplace_explorer_screen.dart';
import '../features/connect/connect_assistant.dart';
import '../features/connect/communication_hub_screen.dart';
import '../features/connect/connect_settings_screen.dart';
import '../features/notifications/notifications_screen.dart';
import '../features/customers/customer_admin_screen.dart';

export 'startup_location_policy.dart' show resolveInitialLocationFor;

part 'app_root.dart';
part 'app_initial_location.dart';

part 'app_routes_part.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: coldDeepLink(),
    redirect: (context, state) {
      final session = ref.read(sessionProvider);
      final ready = session.hasValue || session.hasError;
      final signedIn = session.asData?.value != null;
      final selectedCompanyId = ref.read(selectedCompanyProvider);
      final path = state.matchedLocation;
      final actor = session.asData?.value;
      final companyScoped = PermissionPolicy.isCompanyScopedRoute(
        PermissionPolicy.administrativeAliases[path] ?? path,
      );
      // Staff membership is not the same as storefront catalog visibility.
      final adminCompanies = companyScoped && actor?.isLocalOnly == true
          ? ref.read(localCompaniesProvider)
          : null;
      final companies = ref.read(companiesProvider);
      final availableCompanyIds = adminCompanies != null
          ? adminCompanies.asData?.value.map((row) => '${row['id']}')
          : companies.asData?.value.map((company) => company.id);
      final screenCompanyId = companyScoped
          ? PermissionPolicy.resolveCompanyId(
              actor,
              requestedCompanyId: state.uri.queryParameters['companyId'],
              selectedCompanyId: selectedCompanyId,
              availableCompanyIds: availableCompanyIds,
            )
          : selectedCompanyId;
      final protected =
          path == '/messages' ||
          path == '/cart' ||
          PermissionPolicy.administrativeAliases.containsKey(path) ||
          path == '/orders' ||
          path.startsWith('/orders/') ||
          path == '/account' ||
          path.startsWith('/account/') ||
          path.startsWith('/admin/') ||
          path == '/notifications' ||
          path == '/change-password';
      if (path == '/register' &&
          signedIn &&
          session.asData?.value?.isGuest != true) {
        return '/account';
      }
      final catalogEntry =
          path == '/catalog' ||
          path == '/categories' ||
          path.startsWith('/product/');
      if ((protected || catalogEntry || path == '/register') && !ready) {
        return Uri(
          path: '/loading',
          queryParameters: {'next': state.uri.toString()},
        ).toString();
      }
      if ((protected && !signedIn) || (catalogEntry && session.hasError)) {
        return '/sign-in';
      }
      if (signedIn &&
          session.asData!.value!.mustChangePassword &&
          path != '/change-password') {
        return '/change-password';
      }
      final screenProtected =
          protected ||
          path == '/catalog' ||
          path == '/categories' ||
          path.startsWith('/product/') ||
          path == '/cart' ||
          PermissionPolicy.administrativeAliases.containsKey(path) ||
          path == '/orders' ||
          path.startsWith('/orders/');
      if (signedIn &&
          (adminCompanies?.isLoading ?? companies.isLoading) &&
          screenProtected) {
        final requested = state.uri.toString();
        return Uri(
          path: '/loading',
          queryParameters: {'next': requested},
        ).toString();
      }
      if (signedIn &&
          screenProtected &&
          !PermissionPolicy.screen(
            session.asData?.value,
            path,
            companyId: screenCompanyId,
            availableCompanyIds: availableCompanyIds,
          )) {
        return '/no-permission';
      }
      if (signedIn &&
          (path.startsWith('/admin/') ||
              PermissionPolicy.administrativeAliases.containsKey(path)) &&
          !_allowAdminRoute(
            ref,
            session.asData?.value,
            state,
            selectedCompanyId,
            availableCompanyIds,
          )) {
        return '/account';
      }
      if (path == '/sign-in' &&
          ready &&
          signedIn &&
          session.asData?.value?.isGuest != true) {
        return session.asData?.value?.companyRoles.isEmpty == true
            ? '/account'
            : '/catalog';
      }
      if (path == '/loading' && ready) {
        // The query handoff can be consumed before the browser fragment is read
        // back, so fall back to the real deep link from the address bar.
        final requested = state.uri.queryParameters['next'];
        final next = (requested != null && _isReusableNext(requested))
            ? requested
            : coldDeepLink();
        if (next != '/loading' && _isReusableNext(next)) {
          final nextPath = Uri.parse(next).path;
          final nextScoped = PermissionPolicy.isCompanyScopedRoute(
            PermissionPolicy.administrativeAliases[nextPath] ?? nextPath,
          );
          final waiting = nextScoped && actor?.isLocalOnly == true
              ? ref.read(localCompaniesProvider).isLoading
              : companies.isLoading;
          if (signedIn && waiting) return null;
          return next;
        }
        return signedIn ? '/catalog' : '/sign-in';
      }
      return null;
    },
          routes: _appRouteTable(ref),
  );
  // Keep one router for the app lifetime. Watching session/company state here
  ref.listen(sessionProvider, (_, _) => router.refresh());
  ref.listen(selectedCompanyProvider, (_, _) => router.refresh());
  ref.listen(companiesProvider, (_, _) => router.refresh());
  ref.listen(localCompaniesProvider, (_, _) => router.refresh());
  ref.onDispose(router.dispose);
  return router;
});

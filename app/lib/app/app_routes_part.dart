part of 'app.dart';

/// Route table kept in a part file so app.dart stays within the 499-line limit.
List<RouteBase> _appRouteTable(Ref ref) => [
      GoRoute(path: '/', redirect: (_, _) => '/loading'),
      GoRoute(path: '/sign-in', builder: (_, _) => const SignInScreen()),
      GoRoute(path: '/no-permission', builder: (_, _) => const NoPermissionScreen()),
      GoRoute(
        path: '/register',
        builder: (_, _) => const UnifiedRegistrationScreen(),
      ),
      GoRoute(
        path: '/change-password',
        builder: (_, _) => const ChangePasswordScreen(),
      ),
      GoRoute(path: '/loading', builder: (_, _) => const _LoadingScreen()),
      GoRoute(
        path: '/account/product-license',
        builder: (_, _) => const ProductLicenseScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) {
          final session = ref.read(sessionProvider);
          final signedIn = session.asData?.value != null;
          final selectedCompanyId = ref.read(selectedCompanyProvider);
          final companies = ref.read(companiesProvider);
          final availableCompanyIds = companies.asData?.value.map(
            (company) => company.id,
          );
          final path = state.matchedLocation;
          final currentUser = session.asData?.value;
          final mainNavigationIndexes = <int>[
            if (!signedIn ||
                PermissionPolicy.screen(
                  currentUser,
                  '/catalog',
                  companyId: selectedCompanyId,
                  availableCompanyIds: availableCompanyIds,
                ))
              0,
            if (!signedIn ||
                PermissionPolicy.screen(
                  currentUser,
                  '/categories',
                  companyId: selectedCompanyId,
                  availableCompanyIds: availableCompanyIds,
                ))
              1,
            if (signedIn &&
                PermissionPolicy.screen(
                  currentUser,
                  '/orders',
                  companyId: selectedCompanyId,
                  availableCompanyIds: availableCompanyIds,
                ))
              2,
            if (signedIn &&
                PermissionPolicy.screen(
                  currentUser,
                  '/cart',
                  companyId: selectedCompanyId,
                  availableCompanyIds: availableCompanyIds,
                ))
              3,
            if (signedIn) 4,
          ];
          final selected = path == '/categories'
              ? 1
              : path == '/cart'
              ? 3
              : path.startsWith('/orders')
              ? 2
              : path.startsWith('/account') || path.startsWith('/admin/')
              ? 4
              : 0;
          return UnsavedChangesHost(
            onPop: () {
              if (path.startsWith('/cart') || path.startsWith('/product/')) {
                context.go('/catalog');
                return;
              }
              final current = _mainSection(path);
              final previous = _previousMainSection;
              if (previous != null && previous != current) {
                _previousMainSection = null;
                context.go(previous);
              } else if (current != '/catalog') {
                context.go('/catalog');
              }
            },
            child: Builder(
              builder: (hostContext) => ConnectAssistantOverlay(
                screenName: connectScreenName(path),
                productSlug: state.pathParameters['slug'],
                child: ResponsiveShell(
                  goldIdleLabels: kIsWeb && (!signedIn || currentUser?.isGuest == true),
                  selectedIndex: selected,
                  visibleDestinationIndexes: mainNavigationIndexes,
                  onSelect: (index) {
                    final target = [
                      '/catalog',
                      '/categories',
                      '/orders',
                      '/cart',
                      '/account',
                    ][index];
                    final current = _mainSection(path);
                    UnsavedChangesHost.of(hostContext)
                        .runIfSafe(hostContext, () {
                          if (current != target) _previousMainSection = current;
                          context.go(target);
                        });
                  },
                  child: child,
                ),
              ),
            ),
          );
        },
        routes: [
          GoRoute(
            path: '/catalog',
            builder: (_, state) => StoreScreen(
              initialCategory: state.uri.queryParameters['category'],
              focusSearch: state.uri.queryParameters['focusSearch'] == '1',
            ),
          ),
          GoRoute(
            path: '/categories',
            builder: (_, _) => const CatalogCategoriesScreen(),
          ),
          GoRoute(
            path: '/about',
            builder: (_, _) => const ProductAboutScreen(),
          ),
          GoRoute(path: '/product-types', redirect: (_, _) => '/categories'),
          GoRoute(
            path: '/catalog-editor',
            builder: (_, _) => const CatalogHubScreen(),
          ),
          GoRoute(
            path: '/shipments',
            builder: (_, _) =>
                const ShipmentTrackingScreen(showCategoryManagement: true),
          ),
          GoRoute(
            path: '/product/:slug',
            builder: (_, state) =>
                ProductDetailScreen(slug: state.pathParameters['slug']!),
          ),
          GoRoute(path: '/cart', builder: (_, _) => const CartScreen()),
          GoRoute(path: '/favorites', builder: (_, _) => const StoreFavoritesScreen()),
          GoRoute(
            path: '/notifications',
            builder: (_, _) => const NotificationsScreen(),
          ),
          GoRoute(
            path: '/admin/connect',
            builder: (_, _) => const ConnectSettingsScreen(),
          ),
          GoRoute(
            path: '/communication',
            builder: (_, _) => const CommunicationHubScreen(),
          ),
          GoRoute(
            path: '/admin/storefront',
            builder: (_, _) => const StorefrontAdminScreen(),
          ),
          GoRoute(
            path: '/admin/customers',
            builder: (_, _) => const CustomerAdminScreen(),
          ),
          GoRoute(
            path: '/admin/company-profile',
            builder: (_, _) => const CompanyProfileScreen(),
          ),
          GoRoute(
            path: '/admin/companies',
            builder: (_, _) => const CompanyAdminScreen(),
          ),
          // Keep the legacy URL, but use the same company -> user -> permission
          // flow so user edits cannot be mistaken for a global administration.
          GoRoute(
            path: '/admin/users',
            builder: (_, _) => const PermissionsScreen(),
          ),
          GoRoute(
            path: '/admin/currencies',
            builder: (_, _) => const CurrencySettingsScreen(),
          ),
          GoRoute(
            path: '/admin/tax-policy',
            builder: (_, _) => const TaxPolicyScreen(),
          ),
          GoRoute(
            path: '/admin/local-data',
            builder: (_, _) => const LocalDataManagementScreen(),
          ),
          GoRoute(
            path: '/admin/catalog',
            builder: (_, _) => const CatalogHubScreen(),
          ),
          GoRoute(
            path: '/store-reports',
            builder: (_, _) => const StoreReportsScreen(),
          ),
          GoRoute(
            path: '/admin/inventory',
            builder: (_, _) => const InventoryAdminScreen(),
          ),
          GoRoute(
            path: '/admin/reports',
            builder: (_, _) => const ReportsHubScreen(),
          ),
          GoRoute(
            path: '/admin/reports/financial',
            builder: (_, _) => const FinancialReportsScreen(),
          ),
          GoRoute(
            path: '/admin/order-management',
            builder: (_, _) =>
                const OrderDeskScreen(mode: OrderDeskMode.management),
          ),
          GoRoute(
            path: '/admin/order-approvals',
            builder: (_, _) =>
                const OrderDeskScreen(mode: OrderDeskMode.approvals),
          ),
          GoRoute(
            path: '/admin/settlements',
            builder: (_, _) =>
                const OrderDeskScreen(mode: OrderDeskMode.settlement),
          ),
          GoRoute(
            path: '/admin/customers',
            builder: (_, _) => const CustomerStatementScreen(),
          ),
          GoRoute(
            path: '/admin/banks',
            builder: (_, _) => const BankAccountsScreen(),
          ),
          GoRoute(
            path: '/admin/collections',
            builder: (_, _) => const CustomerCollectionsScreen(),
          ),
          GoRoute(
            path: '/admin/receipt-vouchers',
            builder: (_, _) => const ReceiptVoucherScreen(),
          ),
          GoRoute(
            path: '/admin/reports/visitors',
            builder: (_, _) => const VisitorsReportScreen(),
          ),
          GoRoute(
            path: '/admin/reports/merchants',
            builder: (_, _) => const MerchantsReportScreen(),
          ),
          GoRoute(
            path: '/admin/reports/customers',
            builder: (_, _) => const CustomersReportScreen(),
          ),
          GoRoute(
            path: '/admin/accounts-hub',
            builder: (_, _) => const AccountsHubScreen(),
          ),
          GoRoute(
            path: '/admin/payment-vouchers',
            builder: (_, _) => const PaymentVoucherScreen(),
          ),
          GoRoute(
            path: '/admin/manual-journal',
            builder: (_, _) => const ManualJournalScreen(),
          ),
          GoRoute(
            path: '/admin/journals',
            builder: (_, _) => const JournalEntriesScreen(),
          ),
          ...localPartnerRoutes(),
          GoRoute(
            path: '/admin/delivery-categories',
            builder: (_, _) => const DeliveryCategoriesScreen(),
          ),
          GoRoute(
            path: '/admin/manual-sales',
            builder: (_, _) => const ManualSalesScreen(),
          ),
          GoRoute(
            path: '/admin/accounts',
            builder: (_, _) => const ChartOfAccountsScreen(),
          ),
          GoRoute(
            path: '/admin/cost-centers',
            builder: (_, _) => const CostCenterAdminScreen(),
          ),
          GoRoute(
            path: '/admin/marketplace',
            builder: (_, _) => const MarketplaceExplorerScreen(),
          ),
          GoRoute(
            path: '/admin/purchasing',
            builder: (_, _) => const PurchasingScreen(),
          ),
          GoRoute(
            path: '/admin/purchasing/invoice/new',
            builder: (_, _) => const PurchaseInvoiceScreen(),
          ),
          GoRoute(
            path: '/admin/purchasing/returns/:invoiceId',
            builder: (_, state) => PurchaseInvoiceScreen(
              returnAgainstInvoiceId: state.pathParameters['invoiceId']!,
            ),
          ),
          GoRoute(
            path: '/admin/purchasing/invoice/:orderId',
            builder: (_, state) => PurchaseInvoiceDetailScreen(
              orderId: state.pathParameters['orderId']!,
            ),
          ),
          GoRoute(path: '/orders', builder: (_, _) => const OrdersScreen()),
          GoRoute(
            path: '/orders/:orderId',
            builder: (_, state) =>
                OrderDetailScreen(orderId: state.pathParameters['orderId']!),
          ),
          nativeMessagingRoute(),
          GoRoute(path: '/account', builder: (_, _) => const AccountScreen()),
          GoRoute(
            path: '/account/network-settings',
            builder: (_, _) => const NetworkSettingsScreen(),
          ),
          GoRoute(
            path: '/account/sessions',
            builder: (_, _) => const SessionsScreen(),
          ),
          GoRoute(
            path: '/account/permissions',
            redirect: (_, _) => '/admin/users',
          ),
        ],
      ),
];

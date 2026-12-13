import 'package:flutter_test/flutter_test.dart';

import 'package:app/core/authorization/permission_policy.dart';
import 'package:app/features/auth/auth_repository.dart';

SessionUser _user({
  Map<String, List<String>> permissions = const {},
  bool localAdmin = false,
}) {
  return SessionUser(
    id: 'user-1',
    email: 'user@example.test',
    isLocalAdmin: localAdmin,
    isLocalOnly: localAdmin,
    companyRoles: {
      for (final entry in permissions.entries)
        entry.key: CompanyRoleScope(permissions: entry.value),
    },
  );
}

void main() {
  test('local customers cannot edit shared network settings even with forged administrative flags', () {
    for (final id in ['local-account:probe', 'local-customer:probe']) {
      final user = SessionUser(
        id: id,
        email: '',
        isLocalOnly: true,
        isLocalAdmin: true,
        companyRoles: const {
          'company-a': CompanyRoleScope(
            roles: ['owner'],
            permissions: ['companies:manage'],
          ),
        },
      );
      expect(
        PermissionPolicy.screen(user, '/account/network-settings'),
        isFalse,
      );
      expect(
        PermissionPolicy.screen(user, '/account/network-settings?edit=1'),
        isFalse,
      );
      expect(PermissionPolicy.screen(user, '/account'), isTrue);
      expect(PermissionPolicy.screen(user, '/change-password'), isTrue);
    }
    expect(
      PermissionPolicy.screen(
        _user(localAdmin: true),
        '/account/network-settings',
      ),
      isTrue,
    );
  });
  const companies = ['company-a', 'company-b'];

  test(
    'administrative route matrix is evaluated inside the requested company',
    () {
      final user = _user(
        permissions: {
          'company-a': [
            'catalog:write',
            'accounting:read',
            'companies:manage',
            'payments:write',
            'accounting:write',
            'marketplace:manage',
            'screen:permissions',
          ],
          'company-b': ['reports:read', 'purchasing:write'],
        },
      );

      final expected = <String, bool>{
        '/admin/users': true,
        '/admin/company-profile': true,
        '/admin/currencies': true,
        '/admin/connect': true,
        '/admin/catalog': true,
        '/admin/inventory': true,
        '/admin/reports': false,
        '/admin/cost-centers': true,
        '/admin/accounts': true,
        '/admin/customers': true,
        '/admin/banks': true,
        '/admin/collections': true,
        '/admin/manual-sales': true,
        '/admin/marketplace': true,
        '/admin/purchasing': false,
        '/admin/purchasing/invoice/order-1': false,
      };
      for (final entry in expected.entries) {
        expect(
          PermissionPolicy.route(
            user,
            entry.key,
            companyId: 'company-a',
            availableCompanyIds: companies,
          ),
          entry.value,
          reason: '${entry.key} for company-a',
        );
      }

      expect(
        PermissionPolicy.route(
          user,
          '/admin/reports?companyId=company-b',
          companyId: 'company-b',
          availableCompanyIds: companies,
        ),
        isTrue,
      );
      expect(
        PermissionPolicy.route(
          user,
          '/admin/catalog',
          companyId: 'company-b',
          availableCompanyIds: companies,
        ),
        isFalse,
        reason:
            'catalog permission from company-a must not cross company boundary',
      );
      expect(
        PermissionPolicy.route(
          user,
          '/admin/catalog',
          companyId: 'company-a',
          availableCompanyIds: ['company-b'],
        ),
        isFalse,
        reason: 'a missing company record is never replaced by another company',
      );
    },
  );

  test(
    'same-company requirements do not combine permissions across companies',
    () {
      final split = _user(
        permissions: {
          'company-a': ['accounting:read'],
          'company-b': ['companies:manage', 'payments:write'],
        },
      );

      expect(
        PermissionPolicy.route(split, '/admin/banks', companyId: 'company-a'),
        isFalse,
      );
      expect(
        PermissionPolicy.route(
          split,
          '/admin/collections',
          companyId: 'company-a',
        ),
        isFalse,
      );
    },
  );

  test('device routes require the local-only administrator contract', () {
    final local = _user(localAdmin: true);
    final cloud = _user(
      permissions: {
        'company-a': ['companies:manage', 'screen:permissions'],
      },
    );

    for (final path in ['/admin/companies', '/admin/local-data']) {
      expect(PermissionPolicy.route(local, path), isTrue, reason: path);
      expect(PermissionPolicy.route(cloud, path), isFalse, reason: path);
    }
    expect(PermissionPolicy.route(local, '/admin/users'), isTrue);
    expect(
      PermissionPolicy.route(
        cloud,
        '/admin/users',
        companyId: 'company-a',
        availableCompanyIds: companies,
      ),
      isTrue,
    );
    expect(
      PermissionPolicy.route(
        cloud,
        '/admin/users',
        companyId: 'company-b',
        availableCompanyIds: companies,
      ),
      isFalse,
    );
  });

  test('local administrator store, cart, and banks remain company-scoped', () {
    const localCompany = 'local-admin-company';
    final localManager = _user(
      localAdmin: true,
      permissions: {
        localCompany: [
          'catalog:read',
          'catalog:write',
          'orders:read',
          'orders:write',
          'screen:permissions',
          'accounting:read',
          'companies:manage',
        ],
      },
    );

    expect(
      PermissionPolicy.screen(
        localManager,
        '/catalog',
        companyId: localCompany,
      ),
      isTrue,
    );
    expect(
      PermissionPolicy.screen(localManager, '/cart', companyId: localCompany),
      isTrue,
    );
    expect(
      PermissionPolicy.route(
        localManager,
        '/admin/banks',
        companyId: localCompany,
        availableCompanyIds: const [localCompany],
      ),
      isTrue,
    );
    expect(
      PermissionPolicy.route(
        localManager,
        '/admin/banks',
        companyId: 'another-company',
        availableCompanyIds: const [localCompany],
      ),
      isFalse,
    );
  });

  test('unregistered administrative routes fail closed', () {
    final user = _user(
      permissions: {
        'company-a': ['companies:manage'],
      },
    );
    expect(
      PermissionPolicy.route(
        user,
        '/admin/secret-screen',
        companyId: 'company-a',
      ),
      isFalse,
    );
    expect(
      PermissionPolicy.route(
        user,
        '/admin/catalogue-typo',
        companyId: 'company-a',
      ),
      isFalse,
    );
  });

  test(
    'legacy account permission screen is restricted to authorized admins',
    () {
      final customer = _user(
        permissions: {
          'company-a': ['catalog:read', 'orders:read'],
        },
      );
      final manager = _user(
        permissions: {
          'company-a': ['companies:manage', 'screen:permissions'],
        },
      );
      final screenOnly = _user(
        permissions: {
          'company-a': ['screen:permissions'],
        },
      );
      final managerWithoutScreen = _user(
        permissions: {
          'company-a': ['companies:manage'],
        },
      );

      expect(
        PermissionPolicy.screen(
          customer,
          '/account/permissions',
          companyId: 'company-a',
          availableCompanyIds: companies,
        ),
        isFalse,
      );
      expect(
        PermissionPolicy.screen(
          manager,
          '/account/permissions',
          companyId: 'company-a',
          availableCompanyIds: companies,
        ),
        isTrue,
      );
      expect(
        PermissionPolicy.screen(
          screenOnly,
          '/account/permissions',
          companyId: 'company-a',
        ),
        isFalse,
      );
      expect(
        PermissionPolicy.screen(
          managerWithoutScreen,
          '/account/permissions',
          companyId: 'company-a',
        ),
        isFalse,
      );
    },
  );

  test(
    'store, cart and order screens require the matching company permission',
    () {
      final user = _user(
        permissions: {
          'company-a': ['catalog:read', 'orders:write'],
          'company-b': ['orders:read:any'],
        },
      );
      expect(
        PermissionPolicy.screen(user, '/catalog', companyId: 'company-a'),
        isTrue,
      );
      expect(
        PermissionPolicy.screen(user, '/categories', companyId: 'company-a'),
        isTrue,
      );
      expect(
        PermissionPolicy.screen(user, '/product/item', companyId: 'company-a'),
        isTrue,
      );
      expect(
        PermissionPolicy.screen(user, '/cart', companyId: 'company-a'),
        isTrue,
      );
      expect(
        PermissionPolicy.screen(user, '/orders', companyId: 'company-a'),
        isTrue,
      );
      expect(
        PermissionPolicy.screen(user, '/orders/123', companyId: 'company-b'),
        isTrue,
      );
      expect(
        PermissionPolicy.screen(user, '/cart', companyId: 'company-b'),
        isFalse,
      );
      expect(
        PermissionPolicy.screen(user, '/catalog', companyId: 'company-b'),
        isFalse,
      );
      expect(
        PermissionPolicy.screen(user, '/orders', companyId: 'company-missing'),
        isFalse,
      );
      final customer = _user(
        permissions: {
          'company-a': ['catalog:read', 'orders:read'],
        },
      );
      expect(
        PermissionPolicy.screen(customer, '/cart', companyId: 'company-a'),
        isTrue,
      );
      expect(
        PermissionPolicy.screen(customer, '/cart', companyId: 'company-b'),
        isFalse,
      );
    },
  );

  test('screen permissions are not borrowed across company scopes', () {
    final user = _user(
      permissions: {
        'company-a': ['catalog:read'],
        'company-b': ['orders:write'],
      },
    );
    expect(
      PermissionPolicy.screen(user, '/catalog', companyId: 'company-b'),
      isFalse,
    );
    expect(
      PermissionPolicy.screen(user, '/cart', companyId: 'company-a'),
      isFalse,
    );
  });

  test(
    'deep-link and missing-company resolution never selects an arbitrary scope',
    () {
      final user = _user(
        permissions: {
          'company-a': ['catalog:write'],
          'company-b': ['reports:read'],
        },
      );

      expect(
        PermissionPolicy.resolveCompanyId(
          user,
          requestedCompanyId: 'company-b',
          selectedCompanyId: 'company-a',
          availableCompanyIds: companies,
        ),
        'company-b',
      );
      expect(
        PermissionPolicy.resolveCompanyId(
          user,
          selectedCompanyId: 'company-missing',
          availableCompanyIds: companies,
        ),
        'company-missing',
      );
      expect(
        PermissionPolicy.resolveCompanyId(user, availableCompanyIds: companies),
        isNull,
      );
      expect(
        PermissionPolicy.route(
          user,
          '/admin/catalog',
          companyId: 'company-missing',
          availableCompanyIds: companies,
        ),
        isFalse,
      );
    },
  );
}

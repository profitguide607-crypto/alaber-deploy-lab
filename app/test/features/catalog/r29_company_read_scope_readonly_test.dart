import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/catalog/catalog_company_read_access.dart';
import 'package:app/features/catalog/engine/catalog_engine_repository.dart';

/// Read projections only: no database instance, writes, orders or financial data.
class ReadProjection implements LocalEntityStore {
  @override
  List<Map<String, dynamic>> list(String type) => [
    for (final company in ['alpha', 'beta'])
      if (type == 'company')
        {'id': company}
      else
        {'id': '$company-item', 'company_id': company, 'published': true},
  ];
  @override
  Map<String, dynamic>? get(String type, String id) {
    for (final row in list(type)) {
      if (row['id'] == id) return row;
    }
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('No DB, writes, or unimplemented access allowed');
}

SessionUser actor({
  bool owner = false,
  bool active = true,
  bool passwordChange = false,
  bool read = true,
}) => SessionUser(
  id: 'actor',
  email: 'actor@example.invalid',
  isLocalOnly: true,
  isLocalAdmin: owner,
  isActive: active,
  mustChangePassword: passwordChange,
  companyRoles: {
    'beta': CompanyRoleScope(permissions: read ? ['catalog:read'] : []),
  },
);
void main() {
  test('one user scope does not grant another company', () {
    expect(catalogCompanyReadable(actor(), 'beta'), isTrue);
    expect(catalogCompanyReadable(actor(), 'alpha'), isFalse);
    expect(catalogCompanyReadable(actor(), null), isFalse);
    expect(catalogCompanyReadable(actor(), ''), isFalse);
  });
  test(
    'owner can select each company, not inactive or password-change user',
    () {
      expect(catalogCompanyReadable(actor(owner: true), 'alpha'), isTrue);
      expect(catalogCompanyReadable(actor(active: false), 'beta'), isFalse);
      expect(
        catalogCompanyReadable(actor(passwordChange: true), 'beta'),
        isFalse,
      );
      expect(catalogCompanyReadable(actor(read: false), 'beta'), isFalse);
      expect(catalogCompanyReadable(null, 'beta'), isFalse);
    },
  );
  test('all-company read remains only the permitted union', () {
    final repo = CatalogEngineRepository(
      ReadProjection(),
      canReadCompany: (company) => catalogCompanyReadable(actor(), company),
    );
    expect(repo.products().map((p) => p.id), ['beta-item']);
    expect(repo.products(companyId: 'alpha'), isEmpty);
    expect(repo.byId('alpha-item'), isNull);
    expect(repo.isPublished('alpha-item'), isFalse);
    expect(repo.imageReferences('alpha-item'), isEmpty);
    expect(repo.companies().map((c) => c['id']), ['beta']);
    expect(repo.warehouses(companyId: 'alpha'), isEmpty);
  });
  test('retained repository rechecks changed permission on every read', () {
    var allowed = true;
    final repo = CatalogEngineRepository(
      ReadProjection(),
      canReadCompany: (company) => allowed && company == 'beta',
    );
    expect(repo.products(), hasLength(1));
    allowed = false;
    expect(repo.products(), isEmpty);
    expect(repo.byId('beta-item'), isNull);
    expect(repo.companies(), isEmpty);
  });
  test('production DI and selectors do not use an unscoped company list', () {
    final di = File('lib/features/catalog/catalog_hub_editor_actions.dart')
        .readAsStringSync();
    expect(di, contains('canReadCompany:'));
    expect(di, contains("store.get('session_user', actor.id)"));
    expect(di, contains('ref.watch(sessionProvider)'));
    final hub = File('lib/features/catalog/catalog_hub_screen.dart')
        .readAsStringSync();
    expect(hub, contains('repo.companies()'));
    expect(hub, isNot(contains("repo.store.list('company')")));
  });
}

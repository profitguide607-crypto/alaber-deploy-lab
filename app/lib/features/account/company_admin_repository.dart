import 'dart:math';

import '../../core/authorization/native_imported_role.dart';

import '../../core/local_offline/neutral_company_defaults.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/database/repository_write_scope.dart';
import '../auth/auth_repository.dart';
import '../../core/local_offline/local_offline_seed.dart';
import '../../core/session/session_providers.dart';
import 'local_user_admin_repository.dart';
import 'product_license_store.dart';

const cloudAssignableRoles = <String>{
  'assistant_user',
  'chat_user',
  'customer',
  'catalog_manager',
  'order_manager',
  'accountant',
  'inventory_manager',
  'credit_manager',
};

class _CompanyAdminImplementation {
  _CompanyAdminImplementation(this._ref);
  final Ref _ref;

  Future<List<Map<String, dynamic>>> cloudUsers(String companyId) async {
    _requireId(companyId, 'companyId');
    final response = await _ref
        .read(dioProvider)
        .get<List<dynamic>>(
          '/companies/${Uri.encodeComponent(companyId)}/users',
        );
    final data = response.data;
    if (data == null) {
      throw const FormatException('Invalid company users response');
    }
    return data
        .map((raw) {
          if (raw is! Map) {
            throw const FormatException('Invalid company member');
          }
          final member = Map<String, dynamic>.from(raw);
          final id = member['id']?.toString();
          if (id == null || id.isEmpty) {
            throw const FormatException('Invalid company member id');
          }
          final roles = _sortedStrings(member['roles']);
          final permissions = _sortedStrings(member['permissions']);
          return <String, dynamic>{
            'id': id,
            'email': member['email']?.toString() ?? '',
            'display_name': member['displayName']?.toString() ?? '',
            'is_active': member['status'] == 'active',
            'status': member['status']?.toString() ?? 'unknown',
            'membership_granted_at': member['membershipGrantedAt']?.toString(),
            'roles': roles,
            'permissions': permissions,
            'companyRoles': [
              {
                'companyId': companyId,
                'roles': roles,
                'permissions': permissions,
              },
            ],
            'cloud_member': true,
          };
        })
        .toList(growable: false);
  }

  /// Grants membership to an already registered, active account.
  Future<void> grantMembership(String companyId, String email) async {
    final normalizedEmail = normalizeEmail(email);
    if (!isValidEmail(normalizedEmail)) {
      throw ArgumentError.value(email, 'email');
    }
    _requireId(companyId, 'companyId');
    await _ref
        .read(dioProvider)
        .post<void>(
          '/companies/${Uri.encodeComponent(companyId)}/memberships',
          data: {'email': normalizedEmail},
        );
  }

  Future<void> revokeMembership(String companyId, String userId) async {
    _requireId(companyId, 'companyId');
    _requireId(userId, 'userId');
    await _ref
        .read(dioProvider)
        .post<void>(
          '/companies/${Uri.encodeComponent(companyId)}/access/${Uri.encodeComponent(userId)}/revoke',
          data: <String, dynamic>{},
        );
  }

  Future<void> assignRole(
    String companyId,
    String userId,
    String roleCode,
  ) async {
    _validateRole(companyId, userId, roleCode);
    await _ref
        .read(dioProvider)
        .post<void>(
          '/companies/${Uri.encodeComponent(companyId)}/users/${Uri.encodeComponent(userId)}/roles',
          data: {'roleCode': roleCode},
        );
  }

  Future<void> removeRole(
    String companyId,
    String userId,
    String roleCode,
  ) async {
    _validateRole(companyId, userId, roleCode, removal: true);
    await _ref
        .read(dioProvider)
        .delete<void>(
          '/companies/${Uri.encodeComponent(companyId)}/users/${Uri.encodeComponent(userId)}/roles/${Uri.encodeComponent(roleCode)}',
          data: <String, dynamic>{},
        );
  }

  static String normalizeEmail(String email) => email.trim().toLowerCase();

  static bool isValidEmail(String email) =>
      email.length <= 254 &&
      !email.contains('..') &&
      RegExp(
        r"^[A-Z0-9.!#$%&'*+/=?^_`{|}~-]+@[A-Z0-9](?:[A-Z0-9-]*[A-Z0-9])?(?:\.[A-Z0-9](?:[A-Z0-9-]*[A-Z0-9])?)+$",
        caseSensitive: false,
      ).hasMatch(email);

  void _validateRole(
    String companyId,
    String userId,
    String roleCode, {
    bool removal = false,
  }) {
    _requireId(companyId, 'companyId');
    _requireId(userId, 'userId');
    if (!(cloudAssignableRoles.contains(roleCode) ||
            (removal && isNativeImportedRole(roleCode))) ||
        roleCode == 'admin') {
      throw ArgumentError.value(roleCode, 'roleCode');
    }
  }

  void _requireId(String? value, String name) {
    if (value == null ||
        value.trim().isEmpty ||
        value != value.trim() ||
        value == '.' ||
        value == '..' ||
        RegExp(r'[\x00-\x1F\x7F]').hasMatch(value)) {
      throw ArgumentError.value(value, name);
    }
  }

  List<String> _sortedStrings(dynamic values) =>
      (values as List? ?? const [])
          .map((item) => item.toString())
          .toSet()
          .toList()
        ..sort();

  Future<List<Map<String, dynamic>>> list() async {
    final database = await _ref.read(localDatabaseProvider.future);
    final actor = _ref.read(sessionProvider).asData?.value;
    final rows = LocalEntityStore(database)
        .list('company')
        .where(
          (row) =>
              actor?.isWorkspaceOwner == true ||
              actor?.companyRoles.containsKey('${row['id']}') == true,
        )
        .toList();
    rows.sort(
      (a, b) => (a['name_ar'] ?? a['name_en'] ?? '').toString().compareTo(
        (b['name_ar'] ?? b['name_en'] ?? '').toString(),
      ),
    );
    return rows;
  }

  Future<Map<String, dynamic>> create({
    required String nameAr,
    required String nameEn,
    required String currency,
  }) async {
    final database = await _ref.read(localDatabaseProvider.future);
    final store = LocalEntityStore(database);
    final userId = database.syncMetadata('local_session_user_id');
    if (userId == null || userId.isEmpty) {
      throw StateError('not_authenticated');
    }
    final user = _freshLocalActor(database, store);
    if (!_canManageCompanies(user)) {
      throw StateError('permission_denied');
    }
    final normalized = _normalizeCompany(nameAr, nameEn, currency);
    final permit = await _ref
        .read(productLicenseStoreProvider)
        .permitCreation();
    return database.transaction(() {
      final existing = store.list('company');
      permit.check(database, existing.length);
      final id = existing.isEmpty
          ? defaultAdminCompanyId
          : 'local-company-${DateTime.now().toUtc().microsecondsSinceEpoch}-'
                '${Random.secure().nextInt(0x7fffffff).toRadixString(16)}';
      final company = <String, dynamic>{
        'id': id,
        'name_ar': normalized['name_ar'],
        'name_en': normalized['name_en'],
        'currency': normalized['currency'],
        'functional_currency': normalized['currency'],
        'local_only': true,
        'is_active': true,
      };
      store.put(type: 'company', id: id, payload: company);
      seedNeutralCompanyDefaults(store, id, normalized['currency']!);
      final scopes = (user['companyRoles'] as List? ?? const [])
          .whereType<Map>()
          .map((scope) => scope.cast<String, dynamic>())
          .toList();
      scopes.removeWhere((scope) => scope['companyId']?.toString() == id);
      scopes.add({
        'companyId': id,
        'roles': const ['owner', 'admin'],
        'permissions': _ownerPermissions,
      });
      store.put(
        type: 'session_user',
        id: userId,
        payload: {...user, 'companyRoles': scopes},
      );
      return company;
    });
  }

  Future<Map<String, dynamic>> update({
    required String companyId,
    required String nameAr,
    required String nameEn,
    required String currency,
  }) async {
    final database = await _ref.read(localDatabaseProvider.future);
    final store = LocalEntityStore(database);
    final user = _freshLocalActor(database, store);
    final company = store.get('company', companyId);
    if (company == null || !_canManageCompany(user, companyId)) {
      throw StateError('permission_denied');
    }
    if (company['local_only'] != true) {
      throw StateError('cloud_company_requires_authoritative_update');
    }
    final normalized = _normalizeCompany(nameAr, nameEn, currency);
    if ('${company['currency'] ?? ''}'.toUpperCase() !=
            normalized['currency'] &&
        _hasFinancialDependencies(store, companyId)) {
      throw StateError('company_currency_requires_reviewed_migration');
    }
    final updated = {...company, ...normalized};
    store.put(type: 'company', id: companyId, payload: updated);
    return updated;
  }

  bool _canManageCompanies(Map<String, dynamic> user) =>
      _validLocalActor(user) && user['is_local_admin'] == true;

  bool _canManageCompany(Map<String, dynamic> user, String companyId) {
    if (!_validLocalActor(user)) return false;
    if (user['is_local_admin'] == true) return true;
    final scopes = user['companyRoles'] as List? ?? const [];
    return scopes.whereType<Map>().any(
      (scope) =>
          scope['companyId']?.toString() == companyId &&
          (scope['permissions'] as List? ?? const []).contains(
            'companies:manage',
          ),
    );
  }

  Map<String, dynamic> _freshLocalActor(
    LocalDatabase database,
    LocalEntityStore store,
  ) {
    final actor = _ref.read(sessionProvider).asData?.value;
    final activeId = database.syncMetadata('local_session_user_id');
    if (actor == null || activeId != actor.id) {
      throw StateError('local_actor_mismatch');
    }
    final saved = store.get('session_user', actor.id);
    if (saved == null || !_validLocalActor(saved)) {
      throw StateError('permission_denied');
    }
    return saved;
  }

  bool _validLocalActor(Map<String, dynamic> row) {
    final user = SessionUser.fromJson(row);
    return user.isActive &&
        user.isLocalOnly &&
        !user.isGuest &&
        !user.mustChangePassword;
  }

  Map<String, String> _normalizeCompany(String ar, String en, String currency) {
    ar = ar.trim();
    en = en.trim();
    currency = currency.trim().toUpperCase();
    if (ar.isEmpty) ar = en;
    if (en.isEmpty) en = ar;
    if (ar.length < 2 ||
        en.length < 2 ||
        ar.length > 240 ||
        en.length > 240 ||
        RegExp(r'[\x00-\x1F\x7F]').hasMatch(ar + en) ||
        !RegExp(r'^[A-Z]{3}$').hasMatch(currency)) {
      throw const FormatException('invalid_company_fields');
    }
    return {'name_ar': ar, 'name_en': en, 'currency': currency};
  }

  bool _hasFinancialDependencies(LocalEntityStore store, String company) {
    for (final type in [
      'order',
      'sales_invoice',
      'manual_sales_invoice',
      'ledger_account',
      'bank_account',
      'wallet_account',
      'payment_proof',
      'open_invoice',
      'journal_entry',
      'journal_line',
      'receipt_voucher',
      'purchase_order',
      'purchase_operation',
      'inventory_movement',
      'payment_receipt',
    ]) {
      if (store
          .list(type)
          .any(
            (row) =>
                (row['company_id'] ?? row['companyId'] ?? row['_company']) ==
                company,
          )) {
        return true;
      }
    }
    return false;
  }
}

class CompanyAdminRepository extends _CompanyAdminImplementation {
  CompanyAdminRepository(super.ref);
  static String normalizeEmail(String email) =>
      _CompanyAdminImplementation.normalizeEmail(email);
  static bool isValidEmail(String email) =>
      _CompanyAdminImplementation.isValidEmail(email);
  bool _active() {
    final user = _ref.read(sessionProvider).asData?.value;
    return user != null &&
        user.isActive &&
        !user.isGuest &&
        !user.mustChangePassword;
  }

  bool _cloudAllowed(String c, {bool write = false}) {
    final user = _ref.read(sessionProvider).asData?.value;
    return _active() &&
        user?.isLocalOnly == false &&
        user!.hasPermissionFor(c, 'companies:manage') &&
        (!write || user.hasPermissionFor(c, 'users:manage'));
  }

  Future<T> _scoped<T>(Future<T> Function() work, {bool Function()? allowed}) {
    if (!_active() || (allowed != null && !allowed())) {
      throw StateError('permission_denied');
    }
    return runRepositoryWork(
      _ref,
      work,
      isAllowed: () => _active() && (allowed?.call() ?? true),
    );
  }

  @override
  Future<List<Map<String, dynamic>>> cloudUsers(String companyId) => _scoped(
    () => super.cloudUsers(companyId),
    allowed: () => _cloudAllowed(companyId),
  );
  @override
  Future<void> grantMembership(String companyId, String email) => _scoped(
    () => super.grantMembership(companyId, email),
    allowed: () => _cloudAllowed(companyId, write: true),
  );
  @override
  Future<void> revokeMembership(String companyId, String userId) => _scoped(
    () => super.revokeMembership(companyId, userId),
    allowed: () => _cloudAllowed(companyId, write: true),
  );
  @override
  Future<void> assignRole(String companyId, String userId, String roleCode) =>
      _scoped(
        () => super.assignRole(companyId, userId, roleCode),
        allowed: () => _cloudAllowed(companyId, write: true),
      );
  @override
  Future<void> removeRole(String companyId, String userId, String roleCode) =>
      _scoped(
        () => super.removeRole(companyId, userId, roleCode),
        allowed: () => _cloudAllowed(companyId, write: true),
      );
  @override
  Future<List<Map<String, dynamic>>> list() => _scoped(() => super.list());
  @override
  Future<Map<String, dynamic>> create({
    required String nameAr,
    required String nameEn,
    required String currency,
  }) => _scoped(
    () => super.create(nameAr: nameAr, nameEn: nameEn, currency: currency),
    allowed: () =>
        _ref.read(sessionProvider).asData?.value?.isWorkspaceOwner == true,
  );
  @override
  Future<Map<String, dynamic>> update({
    required String companyId,
    required String nameAr,
    required String nameEn,
    required String currency,
  }) => _scoped(
    () => super.update(
      companyId: companyId,
      nameAr: nameAr,
      nameEn: nameEn,
      currency: currency,
    ),
    allowed: () =>
        _ref
            .read(sessionProvider)
            .asData
            ?.value
            ?.hasPermissionFor(companyId, 'companies:manage') ==
        true,
  );
}

const _ownerPermissions = localUserPermissions;

final companyAdminRepositoryProvider = Provider<CompanyAdminRepository>(
  (ref) => CompanyAdminRepository(ref),
);
final localCompaniesProvider = FutureProvider<List<Map<String, dynamic>>>((
  ref,
) {
  ref.watch(sessionProvider);
  return ref.watch(companyAdminRepositoryProvider).list();
});

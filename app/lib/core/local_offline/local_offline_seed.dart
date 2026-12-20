import '../authorization/access_registry.dart';
import 'neutral_company_defaults.dart';
import '../../features/accounting/collection_agents.dart';
import '../../features/accounting/default_chart_of_accounts.dart';
import '../database/local_database.dart';
import '../database/local_entity_store.dart';
import '../session/local_auth_service.dart';

const defaultAdminIdentifier = 'admin';
const defaultAdminPassword = '123456789Aa123456789Aa';
const defaultAdminUserId = 'local-admin';
const defaultAdminCompanyId = 'local-admin-company';

/// Creates the local administrator when absent without deleting or changing
/// existing local business, catalog, cache, or synchronization data. The
/// seeded password is temporary and must be changed after the first sign-in.
Future<void> seedLocalReviewDatabase(
  LocalDatabase database, [
  LocalAuthService? auth,
]) async {
  const adminMarker = 'local_admin_seed_v1';
  final local = LocalEntityStore(database);
  final restoredCompanyId = database.independentlyRestoredCompanyId;
  final primaryCompanyId = restoredCompanyId ?? defaultAdminCompanyId;
  final existingAdmin = local.get('session_user', defaultAdminUserId);
  if (existingAdmin == null) {
    final user = <String, dynamic>{
      'id': defaultAdminUserId,
      'identifier': defaultAdminIdentifier,
      'email': defaultAdminIdentifier,
      'display_name': 'المدير الرئيسي',
      'phone': null,
      'must_change_password': true,
      'is_local_admin': true,
      'companyRoles': [
        {
          'companyId': primaryCompanyId,
          'roles': ['admin', 'owner'],
          'permissions': registeredPermissions,
        },
      ],
    };
    local.put(type: 'session_user', id: defaultAdminUserId, payload: user);
    if (auth != null) {
      await auth.rememberVerifiedPassword(
        defaultAdminIdentifier,
        defaultAdminPassword,
      );
    }
  } else if (existingAdmin['is_local_admin'] == true && auth != null) {
    // Migrate older local installs that stored only the email credential. Do
    // not replace an existing verifier; create the explicit admin alias only
    // when it is missing so a fresh local login is deterministic and local.
    if (!await auth.hasCredential(defaultAdminIdentifier)) {
      await auth.rememberVerifiedPassword(
        defaultAdminIdentifier,
        defaultAdminPassword,
      );
    }
    if (existingAdmin['identifier']?.toString() != defaultAdminIdentifier) {
      local.put(
        type: 'session_user',
        id: defaultAdminUserId,
        payload: {...existingAdmin, 'identifier': defaultAdminIdentifier},
      );
    }
  }

  // Older local installs may already have the seeded account but lack the
  // permissions required for the store, cart, and local administration.
  // Never apply this migration to a cloud account, even if its id collides.
  if (existingAdmin != null && existingAdmin['is_local_admin'] == true) {
    final roles = (existingAdmin['companyRoles'] as List? ?? const [])
        .map((entry) => Map<String, dynamic>.from(entry as Map))
        .toList();
    final roleIndex = roles.indexWhere(
      (entry) =>
          (entry['companyId'] ?? entry['company_id'])?.toString() ==
          primaryCompanyId,
    );
    if (roleIndex < 0) {
      roles.add({
        'companyId': primaryCompanyId,
        'roles': ['admin', 'owner'],
        'permissions': _localAdminBaselinePermissions,
      });
    } else {
      final role = roles[roleIndex];
      final permissions = (role['permissions'] as List? ?? const [])
          .map((permission) => permission.toString())
          .toSet();
      permissions.addAll(_localAdminBaselinePermissions);
      roles[roleIndex] = {...role, 'permissions': permissions.toList()};
    }
    local.put(
      type: 'session_user',
      id: defaultAdminUserId,
      payload: {
        ...existingAdmin,
        'identifier': defaultAdminIdentifier,
        'companyRoles': roles,
      },
    );
  }

  // Create only the structural workspace records on first launch. Products,
  // categories, customers, orders, and transactions are always user-created.
  final company = local.get('company', defaultAdminCompanyId);
  if (restoredCompanyId == null && company == null) {
    local.put(
      type: 'company',
      id: defaultAdminCompanyId,
      payload: {
        'id': defaultAdminCompanyId,
        'code': 'COMPANY1',
        'name_ar': 'الشركة 1',
        'name_en': 'Company 1',
        'currency': 'YER',
        'functional_currency': 'YER',
        'local_only': true,
        'is_active': true,
      },
    );
    database.transaction(
      () => seedNeutralCompanyDefaults(local, defaultAdminCompanyId, 'YER'),
    );
  }
  if (restoredCompanyId == null) _seedLocalChart(local);
  if (local.get('currency', 'YER') == null) {
    local.put(
      type: 'currency',
      id: 'YER',
      payload: {
        'code': 'YER',
        'minor_unit': 0,
        'source': 'local_workspace',
        'name_ar': 'ريال يمني',
        'name_en': 'Yemeni Rial',
      },
    );
  }
  // Upgrade only the exact legacy workspace default, never an admin-edited
  // currency definition. Amounts are not multiplied or rewritten.
  final yer = local.get('currency', 'YER');
  if (yer != null &&
      yer['minor_unit'] == 2 &&
      yer['name_ar'] == 'ريال يمني' &&
      yer['name_en'] == 'Yemeni Rial' &&
      yer.keys.every(
        (k) => {'code', 'minor_unit', 'name_ar', 'name_en'}.contains(k),
      )) {
    local.put(
      type: 'currency',
      id: 'YER',
      payload: {...yer, 'minor_unit': 0, 'source': 'local_workspace'},
    );
  }
  if (restoredCompanyId == null &&
      local
          .list('warehouse')
          .where(
            (row) => row['company_id']?.toString() == defaultAdminCompanyId,
          )
          .isEmpty) {
    local.put(
      type: 'warehouse',
      id: '$defaultAdminCompanyId:main',
      payload: {
        'id': '$defaultAdminCompanyId:main',
        'company_id': defaultAdminCompanyId,
        'code': 'MAIN',
        'name_ar': 'المستودع الرئيسي',
        'name_en': 'Main warehouse',
        'local_only': true,
        'is_active': true,
        '_scope': defaultAdminCompanyId,
      },
    );
  }

  // R165 (إصلاح 8): منتجات بادئة لواجهة فواتير المبيعات اليدوية — تُزرع
  // مرة واحدة فقط وعند غياب أي منتجات للشركة، فلا تُمس بيانات المستخدم
  // ولا قائمة استعادة. الأصناف تظهر فوراً في حقل «الصنف» بدل فراغ يبدو
  // كحقل مجمد.
  if (restoredCompanyId == null &&
      local
          .list('product')
          .where(
            (row) => row['company_id']?.toString() == defaultAdminCompanyId,
          )
          .isEmpty) {
    const demoProducts = [
      {'sku': 'SEED-001', 'name_ar': 'منتج بادئ ١', 'price': 1000},
      {'sku': 'SEED-002', 'name_ar': 'منتج بادئ ٢', 'price': 2500},
      {'sku': 'SEED-003', 'name_ar': 'منتج بادئ ٣', 'price': 5000},
    ];
    const seedDemoProducts = bool.fromEnvironment('ALABER_DEMO_PRODUCTS', defaultValue: false);
    for (final demo in seedDemoProducts ? demoProducts : const <Map<String, dynamic>>[]) {
      final productId =
          '$defaultAdminCompanyId:seed-${demo['sku']}';
      local.put(
        type: 'product',
        id: productId,
        payload: {
          'id': productId,
          'company_id': defaultAdminCompanyId,
          'sku': demo['sku'],
          'name_ar': demo['name_ar'],
          'status': 'active',
          'is_active': true,
          'variants': [
            {
              'id': '$productId:v1',
              'product_id': productId,
              'sku': demo['sku'],
              'price_minor': demo['price'],
              'is_active': true,
            },
          ],
          '_scope': defaultAdminCompanyId,
        },
      );
    }
  }

  final root = local.get('session_user', defaultAdminUserId);
  if (root != null && root['is_local_admin'] == true) {
    final scopes = (root['companyRoles'] as List? ?? [])
        .whereType<Map>()
        .map((entry) => Map<String, dynamic>.from(entry))
        .toList();
    for (final company in local.list('company')) {
      final id = company['id'].toString();
      final index = scopes.indexWhere((e) => e['companyId'] == id);
      final existing = index < 0 ? <String, dynamic>{} : scopes[index];
      final scope = {
        ...existing,
        'companyId': id,
        'roles': existing['roles'] ?? ['owner', 'admin'],
        'permissions': {
          ...(existing['permissions'] as List? ?? []),
          ...registeredPermissions,
        }.toList(),
      };
      if (index < 0) {
        scopes.add(scope);
      } else {
        scopes[index] = scope;
      }
    }
    local.put(
      type: 'session_user',
      id: defaultAdminUserId,
      payload: {...root, 'companyRoles': scopes},
    );
  }
  if (database.syncMetadata(adminMarker) != 'done') {
    database.setSyncMetadata(adminMarker, 'done');
  }
}

const _localAdminBaselinePermissions = registeredPermissions;

void _seedLocalChart(LocalEntityStore local) {
  // الدليل الكامل (4 مستويات) من مصدر واحد: الأسماء قابلة للتعديل والأكواد ثابتة.
  // idempotent: لا يُنشئ حساباً موجوداً ولا يمسّ أرصدة ولا يستبدل اسماً عدّله المستخدم.
  seedDefaultChart(local, companyId: defaultAdminCompanyId);
  // حسابات المحصلين والموصلين: تُفحص الأدوار والأكواد قبل الإنشاء فلا تتكرر.
  AgentAccounts.seed(local, defaultAdminCompanyId);
  // Delivery categories and prices are owner-managed business configuration.
  // Never initialize distance bands or monetary prices automatically.
}

/// عزل الواجهات: أي مسار إداري أو شاشة إدارة ممنوعة على العميل،
/// وأي بيانات إدارة لا تُعاد للعميل. دالة خالصة تُختبر مباشرة.
library;

enum ViewerRole { guest, customer, staff, admin }

const Set<String> adminOnlyPaths = <String>{
  '/store-reports',
  '/admin/users',
  '/admin/companies',
  '/admin/local-data',
  '/admin/reports',
  '/permissions',
  '/chart-of-accounts',
  '/bank-accounts',
  '/wallet-accounts',
  '/purchasing',
  '/inventory',
};

/// `/catalog` هو المتجر؛ الإدارة لها المسار `/admin/catalog`.
const Set<String> customerAllowedPaths = <String>{
  '/catalog',
  '/categories',
  '/products',
  '/cart',
  '/orders',
  '/account',
  '/register',
};

/// العميل يرى المتجر والسلة والطلبات وحسابه فقط. الإدارة ترى كل شيء.
bool canOpenPath(ViewerRole role, String path) {
  final String normalized = path.split('?').first;
  switch (role) {
    case ViewerRole.admin:
    case ViewerRole.staff:
      return true;
    case ViewerRole.customer:
    case ViewerRole.guest:
      // حتى لو كان المسار مدرجاً في قائمة الإدارة، العميل لا يفتح شاشات الإدارة.
      if (normalized.startsWith('/admin') ||
          normalized.startsWith('/permissions') ||
          normalized == '/chart-of-accounts' ||
          normalized == '/bank-accounts' ||
          normalized == '/wallet-accounts') {
        return false;
      }
      return customerAllowedPaths.contains(normalized) || normalized.startsWith('/product/');
  }
}

/// حجب حقول الإدارة من أي صف بيانات يُعرض للعميل.
Map<String, dynamic> stripAdminFields(Map<String, dynamic> row) {
  const Set<String> hidden = <String>{
    'cost_price',
    'cost_minor',
    'margin_bp',
    'supplier_id',
    'purchase_price',
    'internal_notes',
    'profit',
  };
  return <String, dynamic>{
    for (final MapEntry<String, dynamic> e in row.entries)
      if (!hidden.contains(e.key)) e.key: e.value,
  };
}

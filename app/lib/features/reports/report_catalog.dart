import '../search/search_registry.dart';
import '../auth/auth_repository.dart';
import '../../core/authorization/permission_policy.dart';

/// A directory of existing sources, not another business/reporting database.
class ReportDefinition {
  const ReportDefinition(
    this.id,
    this.title,
    this.route, {
    this.source,
    this.financial = false,
  });
  final String id, title, route;
  final SearchSpec? source;
  final bool financial;
  bool allowed(SessionUser? actor, String company) =>
      actor != null &&
      actor.isActive &&
      !actor.isGuest &&
      !actor.mustChangePassword &&
      actor.hasPermissionFor(company, 'reports:read') &&
      PermissionPolicy.route(actor, route, companyId: company);
}

final reportCatalog = <ReportDefinition>[
  for (final entry in const {
    'trial-balance': 'ميزان المراجعة',
    'profit-and-loss': 'الأرباح والخسائر',
    'balance-sheet': 'الميزانية العمومية',
    'customer-aging': 'أعمار أرصدة العملاء',
    'sales-tax': 'ضريبة المبيعات',
  }.entries)
    ReportDefinition(entry.key, entry.value, '/admin/reports', financial: true),
  const ReportDefinition(
    'account-ledger',
    'كشف حساب — شجرة الحسابات',
    '/admin/accounts',
  ),
  const ReportDefinition(
    'records:receipt-vouchers',
    'سندات القبض',
    '/admin/accounts-hub',
    source: SearchSpec(
      'receipt-vouchers',
      'سندات القبض',
      ['receipt_voucher'],
      '/admin/accounts-hub',
      ['voucher_number', 'payer_name', 'reference', 'memo'],
    ),
  ),
  const ReportDefinition(
    'records:payment-vouchers',
    'سندات الصرف',
    '/admin/accounts-hub',
    source: SearchSpec(
      'payment-vouchers',
      'سندات الصرف',
      ['payment_voucher'],
      '/admin/accounts-hub',
      ['voucher_number', 'payee_name', 'reference', 'memo'],
    ),
  ),
  const ReportDefinition(
    'records:journal-entries',
    'القيود اليدوية',
    '/admin/accounts-hub',
    source: SearchSpec(
      'journal-entries',
      'القيود اليدوية',
      ['catalog_journal_entry'],
      '/admin/accounts-hub',
      ['memo', 'currency'],
    ),
  ),
  for (final spec in searchSpecs)
    ReportDefinition(
      'records:${spec.topic}',
      spec.label,
      spec.route,
      source: spec,
    ),
  const ReportDefinition(
    'records:services',
    'الخدمات',
    '/admin/catalog',
    source: SearchSpec(
      'services',
      'الخدمات',
      ['product'],
      '/admin/catalog',
      ['name_ar', 'name_en', 'sku'],
      activeOnly: true,
    ),
  ),
  const ReportDefinition(
    'records:stock-movements',
    'حركات المخزون',
    '/admin/inventory',
    source: SearchSpec(
      'stock-movements',
      'حركات المخزون',
      ['catalog_stock_move', 'stock_movement'],
      '/admin/inventory',
      ['product_id', 'warehouse_id', 'kind', 'reference', 'source_id'],
    ),
  ),
  const ReportDefinition(
    'manual-sales-invoices',
    'فواتير المبيعات اليدوية',
    '/admin/manual-sales',
    source: SearchSpec(
      'manual-sales-invoices',
      'فواتير المبيعات اليدوية',
      ['manual_sales_posting'],
      '/admin/manual-sales',
      ['invoice_number', 'customer_name', 'currency', 'memo'],
    ),
  ),
  const ReportDefinition(
    'manual-sales-returns',
    'مردودات المبيعات اليدوية',
    '/admin/manual-sales',
    source: SearchSpec(
      'manual-sales-returns',
      'مردودات المبيعات اليدوية',
      ['manual_sales_return'],
      '/admin/manual-sales',
      ['invoice_number', 'customer_name', 'currency', 'memo'],
    ),
  ),
  const ReportDefinition(
    'records:payments',
    'المدفوعات والتحصيل',
    '/admin/collections',
    source: SearchSpec(
      'payments',
      'المدفوعات',
      [
        'receipt_voucher',
        'local_collection',
        'supplier_payment',
        'local_customer_payment',
      ],
      '/admin/collections',
      [
        'voucher_number',
        'receipt_number',
        'payer_name',
        'reference',
        'memo',
        'invoice_id',
      ],
    ),
  ),
];

ReportDefinition reportDefinition(String id) => reportCatalog.firstWhere(
  (r) => r.id == id,
  orElse: () => throw StateError('report_definition_unknown'),
);

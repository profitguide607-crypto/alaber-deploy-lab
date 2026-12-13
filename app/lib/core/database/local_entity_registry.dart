class LocalEntityDescriptor {
  const LocalEntityDescriptor(
    this.type, {
    this.read = true,
    this.create = false,
    this.update = false,
    this.delete = false,
    this.sync = false,
    this.notes = '',
  });
  final String type;
  final bool read;
  final bool create;
  final bool update;
  final bool delete;
  final bool sync;
  final String notes;
}

const localEntityRegistry = <LocalEntityDescriptor>[
  LocalEntityDescriptor(
    'guest_account_link_attempt',
    create: true,
    sync: true,
    notes: 'Explicit reviewed guest link in existing outbox; no bearer or account activation',
  ),
  LocalEntityDescriptor(
    'company_storefront',
    notes: 'Company presentation; guarded local save or verified server response; no generic sync',
  ),
  LocalEntityDescriptor(
    'inventory_command_attempt',
    notes:
        'Local safety barrier only; no generic sync, replay or stock posting',
  ),
  LocalEntityDescriptor(
    'sync_operation_evidence',
    notes: 'Local immutable operation-version evidence; never a generic sync entity',
  ),
  LocalEntityDescriptor(
    'company_accounting_policy',
    notes: 'local-only policy; no generic sync write contract',
  ),
  LocalEntityDescriptor(
    'local_fiscal_close',
    notes: 'Local append-only annual close receipt; no generic sync',
  ),
  LocalEntityDescriptor(
    'local_fiscal_opening',
    notes: 'Opening continuity snapshot, never reposted as duplicate journal',
  ),
  LocalEntityDescriptor('local_sales_tax_settings'),
  LocalEntityDescriptor('local_sales_tax_version'),
  LocalEntityDescriptor('local_sales_tax_rule'),
  LocalEntityDescriptor('company'),
  LocalEntityDescriptor('currency'),
  LocalEntityDescriptor('category'),
  LocalEntityDescriptor('brand'),
  LocalEntityDescriptor('product'),
  LocalEntityDescriptor('product_detail'),
  LocalEntityDescriptor('warehouse', create: true, update: true, sync: true),
  LocalEntityDescriptor(
    'cart_line',
    create: true,
    update: true,
    delete: true,
    sync: true,
  ),
  LocalEntityDescriptor(
    'address',
    create: true,
    update: true,
    delete: true,
    sync: true,
  ),
  LocalEntityDescriptor('order', create: true, update: true, sync: true),
  LocalEntityDescriptor(
    'admin_category',
    create: true,
    update: true,
    delete: true,
    sync: true,
  ),
  LocalEntityDescriptor(
    'admin_product',
    create: true,
    update: true,
    delete: true,
    sync: true,
  ),
  LocalEntityDescriptor('admin_draft'),
  LocalEntityDescriptor(
    'admin_recipe',
    create: true,
    update: true,
    delete: true,
    sync: true,
  ),
  LocalEntityDescriptor(
    'admin_image',
    create: true,
    update: true,
    delete: true,
    sync: true,
  ),
  LocalEntityDescriptor('admin_price', create: true, update: true, sync: true),
  LocalEntityDescriptor('inventory_movement', create: true, sync: true),
  LocalEntityDescriptor('inventory_valuation'),
  LocalEntityDescriptor('inventory_audit'),
  LocalEntityDescriptor('bank_account', create: true, update: true, sync: true),
  LocalEntityDescriptor('open_invoice'),
  LocalEntityDescriptor('manual_sales_invoice', create: true, sync: true),
  LocalEntityDescriptor('manual_sales_report'),
  LocalEntityDescriptor('payment_receipt', create: true, sync: true),
  LocalEntityDescriptor('purchase_operation', create: true, sync: true),
  LocalEntityDescriptor(
    'purchase_order',
    create: true,
    update: true,
    sync: true,
  ),
  LocalEntityDescriptor('purchase_receipt', create: true, sync: true),
  LocalEntityDescriptor(
    'purchase_monetary_event',
    notes:
        'Local immutable supplier monetary evidence; no generic sync applier',
  ),
  LocalEntityDescriptor(
    'foreign_cash_event',
    notes: 'Immutable local cash quantity/carrying evidence; no generic sync applier',
  ),
  LocalEntityDescriptor(
    'supplier_fx_reclassification',
    notes: 'Append-only local FX correction; no generic sync writes',
  ),
  LocalEntityDescriptor('fiscal_period'),
  LocalEntityDescriptor(
    'local_fiscal_period',
    notes: 'Local accounting locks; no generic sync writes',
  ),
  LocalEntityDescriptor('supplier_partner'),
  LocalEntityDescriptor('supplier_statement'),
  LocalEntityDescriptor(
    'cost_center',
    create: true,
    update: true,
    delete: true,
    sync: true,
  ),
  LocalEntityDescriptor('cost_warehouse'),
  LocalEntityDescriptor('cost_assignment', update: true, sync: true),
  LocalEntityDescriptor('cost_access', create: true, delete: true, sync: true),
  LocalEntityDescriptor('financial_report'),
  LocalEntityDescriptor('report_company'),
  LocalEntityDescriptor('report_cost_center'),
  LocalEntityDescriptor('customer'),
  LocalEntityDescriptor('customer_statement'),
  // Account mutations remain online-authoritative until a typed server
  // applier exists; this is only a company-scoped read projection.
  LocalEntityDescriptor(
    'ledger_account',
    notes: 'company-scoped read projection; online-authoritative writes',
  ),
  LocalEntityDescriptor('market_listing'),
  LocalEntityDescriptor('market_source'),
  LocalEntityDescriptor('connect_status'),
  LocalEntityDescriptor('connect_config', update: true, sync: true),
  LocalEntityDescriptor('session_user', update: true),
];

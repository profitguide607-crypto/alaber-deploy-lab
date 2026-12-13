/// Canonical local-first schema.
///
/// This file is the single source of truth for the on-device database. It was
/// extracted from `docs/closure-kit/26-SQL-lf_schema.sql` so that the schema is
/// versioned code with a checksum, not a document that drifts.
///
/// Rules encoded here rather than in application code:
///  * money is always an integer in the minor unit (never a float);
///  * a journal line has exactly one direction (debit xor credit);
///  * every write intent is idempotent through `lf_outbox.operation_id`;
///  * every conflict keeps both payloads until it is resolved.
library;

const int lfSchemaVersion = 1;

/// Executed in order inside a single transaction by [MigrationRunner].
///
/// The migration ledger (`lf_schema_migrations`) is deliberately **not** part of
/// this list: `MigrationRunner` creates it before running anything, so declaring
/// it again would make migration 1 fail with "table already exists".
/// Result: 23 domain tables here + 1 ledger = 24 tables on the device.
const List<String> lfSchemaV1 = <String>[
  // 1 — catalog
  '''CREATE TABLE lf_products (
    id TEXT PRIMARY KEY, company_id TEXT NOT NULL, name TEXT NOT NULL,
    slug TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'draft',
    updated_at_ms INTEGER NOT NULL, server_version INTEGER NOT NULL DEFAULT 0,
    deleted INTEGER NOT NULL DEFAULT 0
  )''',
  '''CREATE TABLE lf_variants (
    id TEXT PRIMARY KEY, product_id TEXT NOT NULL, sku TEXT NOT NULL,
    barcode TEXT, unit TEXT NOT NULL DEFAULT 'piece',
    price_minor INTEGER NOT NULL DEFAULT 0 CHECK (price_minor >= 0),
    updated_at_ms INTEGER NOT NULL, server_version INTEGER NOT NULL DEFAULT 0
  )''',
  '''CREATE TABLE lf_prices (
    id TEXT PRIMARY KEY, variant_id TEXT NOT NULL, currency TEXT NOT NULL,
    price_minor INTEGER NOT NULL CHECK (price_minor >= 0),
    tax_rate_bp INTEGER NOT NULL DEFAULT 0 CHECK (tax_rate_bp >= 0),
    updated_at_ms INTEGER NOT NULL
  )''',
  // 2 — cart and orders
  '''CREATE TABLE lf_cart_lines (
    id TEXT PRIMARY KEY, cart_id TEXT NOT NULL, variant_id TEXT NOT NULL,
    quantity INTEGER NOT NULL CHECK (quantity > 0),
    unit_price_minor INTEGER NOT NULL CHECK (unit_price_minor >= 0),
    updated_at_ms INTEGER NOT NULL
  )''',
  '''CREATE TABLE lf_addresses (
    id TEXT PRIMARY KEY, customer_id TEXT NOT NULL, line1 TEXT NOT NULL,
    city TEXT NOT NULL, region TEXT, country TEXT NOT NULL DEFAULT '',
    updated_at_ms INTEGER NOT NULL
  )''',
  '''CREATE TABLE lf_orders (
    id TEXT PRIMARY KEY, company_id TEXT NOT NULL, customer_id TEXT,
    status TEXT NOT NULL DEFAULT 'draft', total_minor INTEGER NOT NULL DEFAULT 0
      CHECK (total_minor >= 0), currency TEXT NOT NULL DEFAULT '',
    placed_at_ms INTEGER, updated_at_ms INTEGER NOT NULL,
    server_version INTEGER NOT NULL DEFAULT 0, deleted INTEGER NOT NULL DEFAULT 0
  )''',
  '''CREATE TABLE lf_order_lines (
    id TEXT PRIMARY KEY, order_id TEXT NOT NULL, variant_id TEXT NOT NULL,
    quantity INTEGER NOT NULL CHECK (quantity > 0),
    unit_price_minor INTEGER NOT NULL CHECK (unit_price_minor >= 0),
    line_total_minor INTEGER NOT NULL CHECK (line_total_minor >= 0)
  )''',
  // 3 — customers and collections
  '''CREATE TABLE lf_customers (
    id TEXT PRIMARY KEY, company_id TEXT NOT NULL, name TEXT NOT NULL,
    phone TEXT, balance_minor INTEGER NOT NULL DEFAULT 0,
    updated_at_ms INTEGER NOT NULL, server_version INTEGER NOT NULL DEFAULT 0,
    deleted INTEGER NOT NULL DEFAULT 0
  )''',
  '''CREATE TABLE lf_receipts (
    id TEXT PRIMARY KEY, customer_id TEXT NOT NULL, amount_minor INTEGER NOT NULL
      CHECK (amount_minor > 0), method TEXT NOT NULL, currency TEXT NOT NULL,
    received_at_ms INTEGER NOT NULL, updated_at_ms INTEGER NOT NULL
  )''',
  // 4 — inventory (append-only ledger)
  '''CREATE TABLE lf_warehouses (
    id TEXT PRIMARY KEY, company_id TEXT NOT NULL, name TEXT NOT NULL,
    updated_at_ms INTEGER NOT NULL
  )''',
  '''CREATE TABLE lf_stock_ledger (
    id TEXT PRIMARY KEY, warehouse_id TEXT NOT NULL, variant_id TEXT NOT NULL,
    quantity_delta INTEGER NOT NULL CHECK (quantity_delta <> 0),
    reason TEXT NOT NULL, reference_id TEXT, recorded_at_ms INTEGER NOT NULL
  )''',
  // 5 — purchasing
  '''CREATE TABLE lf_purchase_orders (
    id TEXT PRIMARY KEY, supplier_id TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'draft',
    total_minor INTEGER NOT NULL DEFAULT 0 CHECK (total_minor >= 0),
    updated_at_ms INTEGER NOT NULL, server_version INTEGER NOT NULL DEFAULT 0
  )''',
  '''CREATE TABLE lf_purchase_receipts (
    id TEXT PRIMARY KEY, purchase_order_id TEXT NOT NULL,
    received_at_ms INTEGER NOT NULL, updated_at_ms INTEGER NOT NULL
  )''',
  // 6 — journals and tax snapshots
  '''CREATE TABLE lf_journal_entries (
    id TEXT PRIMARY KEY, company_id TEXT NOT NULL, entry_no TEXT NOT NULL,
    posted_at_ms INTEGER, status TEXT NOT NULL DEFAULT 'draft',
    currency TEXT NOT NULL, updated_at_ms INTEGER NOT NULL,
    server_version INTEGER NOT NULL DEFAULT 0
  )''',
  '''CREATE TABLE lf_journal_lines (
    id TEXT PRIMARY KEY, entry_id TEXT NOT NULL, account_id TEXT NOT NULL,
    debit_minor INTEGER NOT NULL DEFAULT 0 CHECK (debit_minor >= 0),
    credit_minor INTEGER NOT NULL DEFAULT 0 CHECK (credit_minor >= 0),
    CHECK ((debit_minor > 0 AND credit_minor = 0) OR (credit_minor > 0 AND debit_minor = 0))
  )''',
  '''CREATE TABLE lf_tax_snapshots (
    id TEXT PRIMARY KEY, company_id TEXT NOT NULL, tax_rate_bp INTEGER NOT NULL
      CHECK (tax_rate_bp >= 0), basis_minor INTEGER NOT NULL CHECK (basis_minor >= 0),
    amount_minor INTEGER NOT NULL CHECK (amount_minor >= 0),
    captured_at_ms INTEGER NOT NULL, jurisdiction TEXT NOT NULL DEFAULT ''
  )''',
  // 7 — banking
  '''CREATE TABLE lf_bank_accounts (
    id TEXT PRIMARY KEY, company_id TEXT NOT NULL, kind TEXT NOT NULL,
    masked_identifier TEXT NOT NULL, currency TEXT NOT NULL,
    active INTEGER NOT NULL DEFAULT 1, updated_at_ms INTEGER NOT NULL
  )''',
  '''CREATE TABLE lf_payments (
    id TEXT PRIMARY KEY, bank_account_id TEXT, amount_minor INTEGER NOT NULL
      CHECK (amount_minor > 0), currency TEXT NOT NULL,
    paid_at_ms INTEGER NOT NULL, updated_at_ms INTEGER NOT NULL
  )''',
  // 8 — authorization cache
  '''CREATE TABLE lf_permission_cache (
    key TEXT PRIMARY KEY, company_id TEXT NOT NULL, user_id TEXT NOT NULL,
    roles_json TEXT NOT NULL, fetched_at_ms INTEGER NOT NULL
  )''',
  // 9 — notifications and settings
  '''CREATE TABLE lf_notifications (
    id TEXT PRIMARY KEY, kind TEXT NOT NULL, payload_json TEXT NOT NULL,
    read_at_ms INTEGER, created_at_ms INTEGER NOT NULL
  )''',
  '''CREATE TABLE lf_settings (
    key TEXT PRIMARY KEY, value TEXT NOT NULL, updated_at_ms INTEGER NOT NULL
  )''',
  // 10 — outbox (the only path a local write leaves the device through)
  '''CREATE TABLE lf_outbox (
    operation_id TEXT PRIMARY KEY, entity_type TEXT NOT NULL,
    entity_id TEXT NOT NULL, operation TEXT NOT NULL,
    scope_key TEXT NOT NULL, payload_json TEXT NOT NULL,
    request_hash TEXT NOT NULL, version INTEGER NOT NULL DEFAULT 1,
    state TEXT NOT NULL DEFAULT 'pending'
      CHECK (state IN ('pending','inflight','failed','dead','done')),
    attempts INTEGER NOT NULL DEFAULT 0 CHECK (attempts >= 0),
    next_attempt_at_ms INTEGER NOT NULL, lease_until_ms INTEGER,
    last_error TEXT, created_at_ms INTEGER NOT NULL, updated_at_ms INTEGER NOT NULL
  )''',
  'CREATE INDEX idx_lf_outbox_due ON lf_outbox(state, next_attempt_at_ms)',
  // 11 — conflicts keep both sides until resolved
  '''CREATE TABLE lf_conflicts (
    id TEXT PRIMARY KEY, operation_id TEXT NOT NULL, entity_type TEXT NOT NULL,
    entity_id TEXT NOT NULL, policy TEXT NOT NULL,
    client_payload_json TEXT NOT NULL, server_payload_json TEXT NOT NULL,
    merged_payload_json TEXT, resolved_at_ms INTEGER, created_at_ms INTEGER NOT NULL
  )''',
];

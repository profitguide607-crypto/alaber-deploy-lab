-- ALABER · PH-2 · T-2-02 · GAP-1 / GAP-2 / GAP-8
-- lf_schema.sql — المخطط المحلي typed (9 مجالات) + ترحيلات التطبيق
--
-- الحالة: DDl جاهز للتطبيق · CODED (لم يُشغَّل على SQLite: تُنفّذه بوابة PH-1)
-- المسار المقترح: app/lib/core/local_first/storage/local_database_migrations/001_baseline.dart
--                 (هذا الملف هو مصدر SQL الحرفي الذي يُضمَّن في الترحيل)
--
-- قواعد إلزامية:
--  1. معرّف عميل (TEXT) كـPRIMARY KEY — لا AUTOINCREMENT.
--  2. company_id في كل جدول (عزل مستأجر).
--  3. server_version + updated_at لكل صف قابل للمزامنة.
--  4. deleted_at للحذف الناعم (لا حذف صلب إلا في الترحيلات).
--  5. append-only لدفتر المخزون والقيود (لا UPDATE، لا DELETE).

PRAGMA foreign_keys = ON;
PRAGMA journal_mode = WAL;

-- ═══ 1) الكتالوج والأسعار ══════════════════════════════════════
CREATE TABLE IF NOT EXISTS lf_products (
  id            TEXT PRIMARY KEY,
  company_id    TEXT NOT NULL,
  sku           TEXT,
  name_ar       TEXT NOT NULL,
  name_en       TEXT,
  category_id   TEXT,
  is_active     INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0,1)),
  server_version INTEGER NOT NULL DEFAULT 0,
  updated_at    TEXT NOT NULL,
  deleted_at    TEXT
);
CREATE UNIQUE INDEX IF NOT EXISTS ux_lf_products_company_sku
  ON lf_products(company_id, sku) WHERE sku IS NOT NULL AND deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS ix_lf_products_company_active
  ON lf_products(company_id, is_active);

CREATE TABLE IF NOT EXISTS lf_variants (
  id             TEXT PRIMARY KEY,
  company_id     TEXT NOT NULL,
  product_id     TEXT NOT NULL REFERENCES lf_products(id),
  barcode        TEXT,
  attributes     TEXT,                      -- JSON
  is_active      INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0,1)),
  server_version INTEGER NOT NULL DEFAULT 0,
  updated_at     TEXT NOT NULL,
  deleted_at     TEXT
);
CREATE UNIQUE INDEX IF NOT EXISTS ux_lf_variants_barcode
  ON lf_variants(company_id, barcode) WHERE barcode IS NOT NULL;
CREATE INDEX IF NOT EXISTS ix_lf_variants_product ON lf_variants(product_id);

CREATE TABLE IF NOT EXISTS lf_prices (
  id             TEXT PRIMARY KEY,
  company_id     TEXT NOT NULL,
  variant_id     TEXT NOT NULL REFERENCES lf_variants(id),
  currency       TEXT NOT NULL CHECK (length(currency) = 3),
  amount_minor   INTEGER NOT NULL CHECK (amount_minor >= 0),   -- لا أعداد عائمة
  tax_policy_id  TEXT,
  valid_from     TEXT NOT NULL,
  server_version INTEGER NOT NULL DEFAULT 0,
  updated_at     TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS ix_lf_prices_variant_currency
  ON lf_prices(variant_id, currency, valid_from);

-- ═══ 2) السلة والعناوين والطلبات ═══════════════════════════════
CREATE TABLE IF NOT EXISTS lf_cart_lines (
  id             TEXT PRIMARY KEY,
  company_id     TEXT NOT NULL,
  user_id        TEXT NOT NULL,
  variant_id     TEXT NOT NULL REFERENCES lf_variants(id),
  quantity       INTEGER NOT NULL CHECK (quantity > 0),
  unit_price_minor INTEGER NOT NULL CHECK (unit_price_minor >= 0),
  currency       TEXT NOT NULL CHECK (length(currency) = 3),
  created_at     TEXT NOT NULL,
  updated_at     TEXT NOT NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS ux_lf_cart_unique_line
  ON lf_cart_lines(company_id, user_id, variant_id);

CREATE TABLE IF NOT EXISTS lf_addresses (
  id          TEXT PRIMARY KEY,
  company_id  TEXT NOT NULL,
  user_id     TEXT NOT NULL,
  label       TEXT,
  city        TEXT,
  district    TEXT,
  street      TEXT,
  details     TEXT,
  is_default  INTEGER NOT NULL DEFAULT 0 CHECK (is_default IN (0,1)),
  updated_at  TEXT NOT NULL,
  deleted_at  TEXT
);
CREATE INDEX IF NOT EXISTS ix_lf_addresses_user ON lf_addresses(company_id, user_id);

CREATE TABLE IF NOT EXISTS lf_orders (
  id                TEXT PRIMARY KEY,
  company_id        TEXT NOT NULL,
  user_id           TEXT NOT NULL,
  client_order_ref  TEXT NOT NULL,          -- idempotency للمزامنة
  status            TEXT NOT NULL CHECK (status IN
                      ('draft','pending','confirmed','fulfilled','cancelled')),
  currency          TEXT NOT NULL CHECK (length(currency) = 3),
  subtotal_minor    INTEGER NOT NULL,
  tax_minor         INTEGER NOT NULL,
  total_minor       INTEGER NOT NULL,
  address_id        TEXT REFERENCES lf_addresses(id),
  sync_state        TEXT NOT NULL DEFAULT 'pending'
                      CHECK (sync_state IN ('pending','synced','conflict','failed')),
  server_version    INTEGER NOT NULL DEFAULT 0,
  created_at        TEXT NOT NULL,
  updated_at        TEXT NOT NULL,
  deleted_at        TEXT
);
CREATE UNIQUE INDEX IF NOT EXISTS ux_lf_orders_client_ref
  ON lf_orders(company_id, client_order_ref);
CREATE INDEX IF NOT EXISTS ix_lf_orders_sync ON lf_orders(sync_state, updated_at);

CREATE TABLE IF NOT EXISTS lf_order_lines (
  id               TEXT PRIMARY KEY,
  company_id       TEXT NOT NULL,
  order_id         TEXT NOT NULL REFERENCES lf_orders(id) ON DELETE CASCADE,
  variant_id       TEXT NOT NULL REFERENCES lf_variants(id),
  quantity         INTEGER NOT NULL CHECK (quantity > 0),
  unit_price_minor INTEGER NOT NULL CHECK (unit_price_minor >= 0),
  tax_minor        INTEGER NOT NULL DEFAULT 0,
  total_minor      INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS ix_lf_order_lines_order ON lf_order_lines(order_id);

-- ═══ 3) العملاء والتحصيل ═══════════════════════════════════════
CREATE TABLE IF NOT EXISTS lf_customers (
  id             TEXT PRIMARY KEY,
  company_id     TEXT NOT NULL,
  name           TEXT NOT NULL,
  phone          TEXT,
  email          TEXT,
  account_id     TEXT,
  server_version INTEGER NOT NULL DEFAULT 0,
  updated_at     TEXT NOT NULL,
  deleted_at     TEXT
);
CREATE INDEX IF NOT EXISTS ix_lf_customers_company ON lf_customers(company_id);

CREATE TABLE IF NOT EXISTS lf_receipts (
  id             TEXT PRIMARY KEY,
  company_id     TEXT NOT NULL,
  customer_id    TEXT REFERENCES lf_customers(id),
  invoice_id     TEXT,
  amount_minor   INTEGER NOT NULL CHECK (amount_minor > 0),
  currency       TEXT NOT NULL CHECK (length(currency) = 3),
  method         TEXT NOT NULL CHECK (method IN ('cash','bank','wallet','credit')),
  received_at    TEXT NOT NULL,
  client_ref     TEXT NOT NULL,
  sync_state     TEXT NOT NULL DEFAULT 'pending'
                   CHECK (sync_state IN ('pending','synced','conflict','failed')),
  updated_at     TEXT NOT NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS ux_lf_receipts_client_ref
  ON lf_receipts(company_id, client_ref);

-- ═══ 4) المخزون (append-only) ══════════════════════════════════
CREATE TABLE IF NOT EXISTS lf_warehouses (
  id          TEXT PRIMARY KEY,
  company_id  TEXT NOT NULL,
  code        TEXT NOT NULL,
  name        TEXT NOT NULL,
  is_active   INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0,1)),
  updated_at  TEXT NOT NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS ux_lf_warehouses_code
  ON lf_warehouses(company_id, code);

CREATE TABLE IF NOT EXISTS lf_stock_ledger (
  id             TEXT PRIMARY KEY,
  company_id     TEXT NOT NULL,
  warehouse_id   TEXT NOT NULL REFERENCES lf_warehouses(id),
  variant_id     TEXT NOT NULL REFERENCES lf_variants(id),
  quantity_delta INTEGER NOT NULL CHECK (quantity_delta <> 0),
  reason         TEXT NOT NULL CHECK (reason IN
                   ('sale','return','receipt','adjustment','transfer','opening')),
  reference_id   TEXT,
  occurred_at    TEXT NOT NULL,
  client_ref     TEXT NOT NULL,
  updated_at     TEXT NOT NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS ux_lf_stock_client_ref
  ON lf_stock_ledger(company_id, client_ref);
CREATE INDEX IF NOT EXISTS ix_lf_stock_variant_wh
  ON lf_stock_ledger(company_id, warehouse_id, variant_id, occurred_at);

-- ═══ 5) الشراء ═════════════════════════════════════════════════
CREATE TABLE IF NOT EXISTS lf_purchase_orders (
  id             TEXT PRIMARY KEY,
  company_id     TEXT NOT NULL,
  supplier_id    TEXT,
  warehouse_id   TEXT REFERENCES lf_warehouses(id),
  status         TEXT NOT NULL CHECK (status IN ('draft','sent','received','cancelled')),
  currency       TEXT NOT NULL CHECK (length(currency) = 3),
  total_minor    INTEGER NOT NULL,
  client_ref     TEXT NOT NULL,
  sync_state     TEXT NOT NULL DEFAULT 'pending',
  server_version INTEGER NOT NULL DEFAULT 0,
  updated_at     TEXT NOT NULL,
  deleted_at     TEXT
);
CREATE UNIQUE INDEX IF NOT EXISTS ux_lf_po_client_ref
  ON lf_purchase_orders(company_id, client_ref);

CREATE TABLE IF NOT EXISTS lf_purchase_receipts (
  id                TEXT PRIMARY KEY,
  company_id        TEXT NOT NULL,
  purchase_order_id TEXT NOT NULL REFERENCES lf_purchase_orders(id),
  received_at       TEXT NOT NULL,
  total_minor       INTEGER NOT NULL,
  client_ref        TEXT NOT NULL,
  updated_at        TEXT NOT NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS ux_lf_pr_client_ref
  ON lf_purchase_receipts(company_id, client_ref);

-- ═══ 6) القيود والفواتير والضرائب (append-only) ════════════════
CREATE TABLE IF NOT EXISTS lf_journal_entries (
  id             TEXT PRIMARY KEY,
  company_id     TEXT NOT NULL,
  entry_no       TEXT,
  entry_date     TEXT NOT NULL,
  memo           TEXT,
  source_type    TEXT NOT NULL,
  source_id      TEXT,
  period_locked  INTEGER NOT NULL DEFAULT 0 CHECK (period_locked IN (0,1)),
  client_ref     TEXT NOT NULL,
  sync_state     TEXT NOT NULL DEFAULT 'pending',
  updated_at     TEXT NOT NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS ux_lf_journal_client_ref
  ON lf_journal_entries(company_id, client_ref);

CREATE TABLE IF NOT EXISTS lf_journal_lines (
  id              TEXT PRIMARY KEY,
  company_id      TEXT NOT NULL,
  entry_id        TEXT NOT NULL REFERENCES lf_journal_entries(id) ON DELETE CASCADE,
  account_id      TEXT NOT NULL,
  cost_center_id  TEXT,
  debit_minor     INTEGER NOT NULL DEFAULT 0 CHECK (debit_minor >= 0),
  credit_minor    INTEGER NOT NULL DEFAULT 0 CHECK (credit_minor >= 0),
  currency        TEXT NOT NULL CHECK (length(currency) = 3),
  -- قيد قاعدة البيانات: لا سطر بلا اتجاه، ولا سطر باتجاهين.
  CHECK ((debit_minor > 0 AND credit_minor = 0)
      OR (credit_minor > 0 AND debit_minor = 0))
);
CREATE INDEX IF NOT EXISTS ix_lf_journal_lines_entry ON lf_journal_lines(entry_id);

CREATE TABLE IF NOT EXISTS lf_tax_snapshots (
  id             TEXT PRIMARY KEY,
  company_id     TEXT NOT NULL,
  policy_id      TEXT NOT NULL,
  policy_version INTEGER NOT NULL,
  rate_bp        INTEGER NOT NULL CHECK (rate_bp >= 0),   -- basis points: 1500 = 15%
  jurisdiction   TEXT NOT NULL,
  effective_from TEXT NOT NULL,
  updated_at     TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS ix_lf_tax_policy_version
  ON lf_tax_snapshots(company_id, policy_id, policy_version);

-- ═══ 7) البنوك والمحافظ ════════════════════════════════════════
CREATE TABLE IF NOT EXISTS lf_bank_accounts (
  id          TEXT PRIMARY KEY,
  company_id  TEXT NOT NULL,
  kind        TEXT NOT NULL CHECK (kind IN ('bank','wallet')),
  name        TEXT NOT NULL,
  account_id  TEXT,
  currency    TEXT NOT NULL CHECK (length(currency) = 3),
  is_active   INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0,1)),
  updated_at  TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS lf_payments (
  id               TEXT PRIMARY KEY,
  company_id       TEXT NOT NULL,
  bank_account_id  TEXT REFERENCES lf_bank_accounts(id),
  direction        TEXT NOT NULL CHECK (direction IN ('in','out')),
  amount_minor     INTEGER NOT NULL CHECK (amount_minor > 0),
  currency         TEXT NOT NULL CHECK (length(currency) = 3),
  proof_ref        TEXT,
  client_ref       TEXT NOT NULL,
  sync_state       TEXT NOT NULL DEFAULT 'pending',
  occurred_at      TEXT NOT NULL,
  updated_at       TEXT NOT NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS ux_lf_payments_client_ref
  ON lf_payments(company_id, client_ref);

-- ═══ 8) المستخدمون والصلاحيات (cache للفحص fail-closed فقط) ════
CREATE TABLE IF NOT EXISTS lf_permission_cache (
  id          TEXT PRIMARY KEY,
  company_id  TEXT NOT NULL,
  user_id     TEXT NOT NULL,
  role_code   TEXT NOT NULL,
  permission  TEXT NOT NULL,
  fetched_at  TEXT NOT NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS ux_lf_perm_unique
  ON lf_permission_cache(company_id, user_id, role_code, permission);

-- ═══ 9) الإشعارات والإعدادات ═══════════════════════════════════
CREATE TABLE IF NOT EXISTS lf_notifications (
  id          TEXT PRIMARY KEY,
  company_id  TEXT NOT NULL,
  user_id     TEXT NOT NULL,
  title       TEXT NOT NULL,
  body        TEXT,
  is_read     INTEGER NOT NULL DEFAULT 0 CHECK (is_read IN (0,1)),
  created_at  TEXT NOT NULL,
  updated_at  TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS ix_lf_notifications_user
  ON lf_notifications(company_id, user_id, is_read, created_at);

CREATE TABLE IF NOT EXISTS lf_settings (
  id          TEXT PRIMARY KEY,
  company_id  TEXT NOT NULL,
  scope       TEXT NOT NULL CHECK (scope IN ('user','company','device')),
  key         TEXT NOT NULL,
  value       TEXT NOT NULL,
  updated_at  TEXT NOT NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS ux_lf_settings_key
  ON lf_settings(company_id, scope, key);

-- ═══ 10) OUTBOX (GAP-3 / GAP-10) ═══════════════════════════════
CREATE TABLE IF NOT EXISTS lf_outbox (
  id              TEXT PRIMARY KEY,
  company_id      TEXT NOT NULL,
  user_id         TEXT NOT NULL,
  device_id       TEXT NOT NULL,
  entity_type     TEXT NOT NULL,
  operation       TEXT NOT NULL CHECK (operation IN ('create','update','delete')),
  operation_id    TEXT NOT NULL UNIQUE,      -- idempotency: ثابت لكل نيّة كتابة
  payload         TEXT NOT NULL,
  payload_hash    TEXT NOT NULL,
  state           TEXT NOT NULL DEFAULT 'pending'
                    CHECK (state IN ('pending','inflight','failed','dead','done')),
  attempts        INTEGER NOT NULL DEFAULT 0 CHECK (attempts >= 0),
  next_attempt_at TEXT NOT NULL,
  last_error      TEXT,
  created_at      TEXT NOT NULL,
  updated_at      TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS ix_lf_outbox_ready
  ON lf_outbox(state, next_attempt_at);
CREATE INDEX IF NOT EXISTS ix_lf_outbox_entity
  ON lf_outbox(company_id, entity_type, state);

-- ═══ 11) سجل التعارضات (GAP-4) ═════════════════════════════════
CREATE TABLE IF NOT EXISTS lf_conflicts (
  id              TEXT PRIMARY KEY,
  company_id      TEXT NOT NULL,
  entity_type     TEXT NOT NULL,
  entity_id       TEXT NOT NULL,
  local_payload   TEXT NOT NULL,
  server_payload  TEXT NOT NULL,
  policy          TEXT NOT NULL CHECK (policy IN
                    ('server_wins','client_wins','field_merge','manual')),
  resolution      TEXT,
  resolved_at     TEXT,
  created_at      TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS ix_lf_conflicts_open
  ON lf_conflicts(company_id, resolved_at);

-- ═══ 12) سجل الترحيلات (GAP-2 / GAP-8) ═════════════════════════
CREATE TABLE IF NOT EXISTS lf_schema_migrations (
  version     INTEGER PRIMARY KEY,
  name        TEXT NOT NULL,
  checksum    TEXT NOT NULL,               -- SHA-256 للنص المنفَّذ
  applied_at  TEXT NOT NULL
);

-- ملاحظة المعمار:
--   user_version يأتي من PRAGMA، وهذا الجدول يحفظ البصمة (checksum) لكل ترحيل
--   فيمنع تشغيل ترحيل مُعدَّل — نفس فكرة بصمات SHA في ترحيلات الخادم (001..058).

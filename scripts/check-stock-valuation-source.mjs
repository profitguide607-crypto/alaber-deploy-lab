// Static source contracts only. Does not execute stock, sales or accounting operations.
import {readFileSync} from 'node:fs';
import {resolve, dirname} from 'node:path';
import {fileURLToPath} from 'node:url';
const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const read = p => readFileSync(resolve(root, p), 'utf8');
const stock = read('app/lib/features/catalog/engine/catalog_stock.dart');
const value = read('app/lib/features/catalog/engine/catalog_stock_valuation.dart');
const sales = read('app/lib/features/accounting/local_sales_accounting.dart');
const receipt = read('app/lib/features/accounting/sales_receipt_posting.dart');
const returns = read('app/lib/features/accounting/sales_aftercare_posting.dart');
const failure = read('app/lib/features/accounting/sales_failed_delivery.dart');
const ui = read('app/lib/features/orders/order_desk_screens.dart');
const purchase = read('app/lib/features/purchasing/purchase_posting.dart');
const checks = [];
const check = (name, passed) => checks.push({name, passed: Boolean(passed)});
check('Movement format adds an exact value while retaining historical multiplication fallback',
  stock.includes('final int? totalCostMinor') && stock.includes('totalCostMinor ?? quantity * unitCost'));
check('Exact value is serialized and read from the existing movement record',
  stock.includes("'total_cost_minor': totalCostMinor") && stock.includes("row['total_cost_minor'] as int?"));
check('The same StockBook is extended, not replaced with a second stock repository',
  stock.includes("part 'catalog_stock_valuation.dart'") && value.includes('extension StockBookValuation on StockBook'));
check('Valuation is read-only and does not mutate or queue historical data',
  !/store\.(put|remove|putAndQueue)|database\.(execute|upsert|enqueue)/.test(value));
check('Cost allocation uses BigInt numerator and denominator',
  value.includes('BigInt.from(valueMinor) * BigInt.from(requested)') && value.includes('BigInt.from(quantity)'));
check('Complete depletion allocates the entire remaining exact carrying value',
  value.includes('if (requested == quantity) return valueMinor'));
check('Non-positive and excessive valued quantities are rejected',
  value.includes('requested <= 0 || requested > quantity') && value.includes('insufficient_valued_stock'));
check('Unit-cost display is not used as the exact carrying value',
  value.includes('displayUnitCost') && sales.includes('totalCostMinor: cost') && sales.includes('valuation.costFor(quantity)'));
check('Product-card cost is not used for shipment pricing',
  !sales.includes("row['cost_price']") && !sales.includes("row['cost_price_minor']") && sales.includes('book.valuation('));
check('Scope includes company warehouse product and currency',
  ['company_id', 'warehouse_id', 'product_id', 'currency'].every(k => value.includes(`row['${k}']`)) && value.includes('stock_scope_invalid'));
check('Missing receipt does not manufacture opening carrying value from the product card',
  value.includes('if (!hasReceipt)') && value.includes('stock_opening_receipt_required'));
check('Mixed historical cost currencies require a real conversion contract',
  value.includes("row['currency'] != currency") && value.includes('stock_currency_conversion_required'));
check('Unclassified stock movements are held, not treated as free stock',
  value.includes('stock_movement_kind_requires_review') && !value.includes('orElse:'));
check('Raw stock quantity sign is independently validated',
  value.includes("row['signed_qty'] != direction * qty"));
check('Integer precision bounds are enforced before and after aggregation',
  value.includes('9007199254740991') && value.includes('value > _maximum') && value.includes('quantity > _maximum'));
check('Zero quantity with residual carrying value requires reconciliation',
  value.includes('quantity == BigInt.zero && value != BigInt.zero'));
check('Inventory reconciliation reads physical movements and independent journal lines',
  value.includes('store.list(StockBook.type)') && value.includes('store.list(StockBook.journalType)') && value.includes('stock != ledger'));
check('Inventory account must be unique active posting asset in the currency',
  value.includes('accounts.length != 1') && value.includes("r['account_type'] == 'asset'") && value.includes('ChartRole.inventoryMain') && value.includes('.contains(currency)'));
check('Immutable journal evidence and declared totals must match actual lines',
  value.includes("row['immutable'] != true") && value.includes("row['total_debit']") && value.includes('debit != credit'));
check('Replay preserves prior shipment value instead of repricing against later stock',
  sales.indexOf('if (oldMoves.isNotEmpty)') < sales.indexOf('book.valuation(') && sales.includes('shipment_history_requires_review'));
check('Replay validates quantity warehouse currency and movement type',
  sales.includes('m.kind == StockMoveKind.sale') && sales.includes("m.currency == order['currency']") && sales.includes("m.quantity == number(item['quantity'])"));
check('Movement and its journal are committed through the existing transaction API',
  stock.includes('store.database.transaction(() => _postWithEntry(move, entry))'));
check('Changed payload with an existing stock id is a conflict, not silent success',
  stock.includes('stock_idempotency_conflict') && stock.includes('expected.keys.any((key) => previous[key] != expected[key])'));
check('Existing journal ids cannot be overwritten by a different new movement',
  stock.includes('store.get(journalType, entry.id) != null') && stock.includes('stock_movement_invalid_or_journal_duplicate'));
check('Posting account availability and currency are checked outside asserts',
  stock.includes('stock_posting_account_invalid') && stock.includes('.contains(move.currency)') && stock.includes('line.debit < 0'));
check('Atomic write persistence is checked before reporting success',
  stock.includes('stock_atomic_write_not_persisted') && stock.includes('final savedJournal = store.get(journalType, entry.id)'));
check('Receipt recognition uses the stored exact shipment cost',
  receipt.includes('final value = move.totalCost') && receipt.includes('sum + m.totalCost') && !receipt.includes('m.quantity * m.unitCost'));
check('Partial-return cost uses cumulative allocation of the original shipment total',
  returns.includes("'cost_minor': LocalSalesTax.share(") && returns.includes("shipment['total_cost_minor']") && returns.includes('before,') && returns.includes("totalCostMinor: line['cost_minor'] == null"));
check('Return source warehouse currency and invoiced quantity must match shipment',
  returns.includes("shipment['currency'] != bill['currency']") && returns.includes("number(shipment['quantity']) != number(matches.single['quantity'])"));
check('Failed delivery restores the exact value actually shipped',
  failure.includes('final cost = move.totalCost') && failure.includes('totalCostMinor: move.totalCost'));
check('Action screen explains reconciliation opening currency and insufficient stock holds',
  ui.includes('Text(_actionError(error))') && ['stock_ledger_reconciliation_required', 'stock_opening_receipt_required', 'stock_currency_conversion_required', 'insufficient_valued_stock'].every(k => ui.includes(k)));
check('Discrepancy holds never manufacture a balancing journal',
  value.includes('stock != ledger') && value.includes('stock_ledger_reconciliation_required') && !value.includes('JournalEntry('));
console.log(JSON.stringify({static_only: true, business_transactions_executed: false,
  financial_acceptance: false,
  known_findings: {legacy_purchase_may_double_post_inventory:
    purchase.includes('_writeEntry(entry);') && purchase.includes('stock.post(')},
  checks, passed: checks.every(c => c.passed)}, null, 2));
process.exitCode = checks.every(c => c.passed) ? 0 : 1;

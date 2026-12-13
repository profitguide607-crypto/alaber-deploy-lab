import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

// Lexical source contracts only. Never imports app/server code or opens SQLite.
const source = (path) => readFileSync(new URL(`../${path}`, import.meta.url), 'utf8');
const company = source('app/lib/features/account/company_admin_repository.dart');
const root = source('app/lib/features/cart/commerce_repository.dart');
const scoped = source('app/lib/features/cart/commerce_scoped_operations.dart');
const commerce = source('app/lib/features/cart/commerce_addresses_orders.dart');
const helpers = source('app/lib/features/cart/commerce_repository_helpers.dart');
const checkout = source('app/lib/features/cart/commerce_checkout_remote.dart');
const shared = source('app/lib/core/database/repository_write_scope.dart');
const commands = source('app/lib/features/cart/commerce_address_commands.dart');
const addressSender = source('app/lib/core/sync/address_sync_transport.dart');
const engine = source('app/lib/core/sync/sync_engine.dart');
const commerceSender=source('app/lib/core/sync/commerce_sync_transport.dart');
const checks = [];
function check(name, work) {
  try { work(); checks.push({ name, passed: true }); }
  catch (error) { checks.push({ name, passed: false, error: error.message }); }
}
const includes = (text, tokens) => tokens.forEach((token) => assert.ok(text.includes(token), token));
check('Actor and company captured before database future', () => {
  assert.ok(shared.indexOf('final actor =') < shared.indexOf('await ref.read(localDatabaseProvider.future)'));
  assert.ok(shared.indexOf('final company =') < shared.indexOf('await ref.read(localDatabaseProvider.future)'));
  includes(shared, ['identical(', 'database.guardDeferredWrites(work, isCurrent: current)', 'database.isClosed']);
});
check('Company operations enter a single guarded facade', () => {
  includes(company, ['class CompanyAdminRepository extends _CompanyAdminImplementation', 'return runRepositoryWork(', 'isAllowed:', 'user.isActive', '!user.isGuest', '!user.mustChangePassword']);
  for (const method of ['cloudUsers','grantMembership','revokeMembership','assignRole','removeRole','list','create','update']) assert.ok(company.split(`super.${method}(`).length === 2, method);
});
check('Cloud membership writes require both server permissions', () => {
  includes(company, ["hasPermissionFor(c, 'companies:manage')", "hasPermissionFor(c, 'users:manage')", 'user?.isLocalOnly == false']);
  assert.equal((company.match(/write: true/g) || []).length, 4);
});
check('Company actor revalidated from the local session record', () => {
  includes(company, ["database.syncMetadata('local_session_user_id')", "store.get('session_user', actor.id)", 'activeId != actor.id', '_validLocalActor(saved)']);
});
check('Company creation and owner membership share one transaction', () => {
  const create = company.slice(company.indexOf('Future<Map<String, dynamic>> create('), company.indexOf('Future<Map<String, dynamic>> update('));
  includes(create, ['return database.transaction(()', "store.put(type: 'company'", "type: 'session_user'", 'Random.secure()', "'companyRoles': scopes"]);
  assert.ok(create.indexOf('return database.transaction') < create.indexOf("store.put(type: 'company'"));
});
check('Creation has no fixed numerical company cap or demo tenant names', () => {
  assert.ok(!/Nova\s*Clear|Al.?Aber|companyCount\s*[<>=]+\s*\d|existing\.length\s*[<>=]+\s*\d/i.test(company));
  includes(company, ['defaultAdminCompanyId', 'existing.isEmpty']);
});
check('Local company writes do not pretend to update cloud companies', () => {
  includes(company, ["company['local_only'] != true", 'cloud_company_requires_authoritative_update', '_normalizeCompany', '_hasFinancialDependencies', 'company_currency_requires_reviewed_migration']);
});
check('Cloud route segments encoded and admin escalation not assignable', () => {
  includes(company, ['Uri.encodeComponent(companyId)', 'Uri.encodeComponent(userId)', 'Uri.encodeComponent(roleCode)', "roleCode == 'admin'", 'cloudAssignableRoles.contains(roleCode)']);
});
check('Company listing scoped to actor and provider session changes', () => {
  includes(company, ['actor?.isWorkspaceOwner == true', 'actor?.companyRoles.containsKey', 'ref.watch(sessionProvider)']);
});
check('Commerce scope keeps actor company database and warehouse fences', () => {
  includes(scoped, ['runRepositoryWork(_ref, work, isAllowed: allowed)', 'selectedWarehouseProvider) == warehouse', '!user.mustChangePassword', "hasPermissionFor(company, 'orders:write')"]);
});
check('All ten selected public commerce operations enter the scoped boundary', () => {
  for (const name of ['addresses','addAddress','updateAddress','deleteAddress','orders','order','invoicePdf','invoiceThermalFile','changeOrderStatus','changeShipmentStatus']) assert.ok(new RegExp(`\\b${name}\\(`).test(scoped), name);
  assert.ok((scoped.match(/_commerceWork\(/g) || []).length >= 13);
});
check('Quiet refresh callbacks also enter scoped work', () => {
  includes(scoped, ['_commerceWork(() => _loadAddresses(scope))', '_commerceWork(() => _loadOrders(scope))', '_commerceWork(() => _loadOrder(scope, id))']);
});
check('Address response owner and update ID validated', () => {
  includes(scoped, ['_validateAddressRow', "row['user_id']", "row['owner_account_id']", 'expectedId != null && id != expectedId', 'address_actor_or_id_mismatch']);
  includes(commands, ['address_not_in_current_scope']);
  includes(addressSender, ["result['id'] != id", "result['user_id'] != actor"]);
});
check('Address refresh validates before first transaction and retains outbox work', () => {
  const block = commerce.slice(0, commerce.indexOf('_addressesImpl()'));
  assert.ok(block.indexOf('_validateAddressRow(row)') < block.indexOf('local.database.transaction'));
  includes(block, ["addressHasUnsettledOperation(", "'address'", 'serverIds.contains(id)', "local.listScoped('address', scope)"]);
});
check('Address acknowledgement and projections are atomic in the canonical engine', () => {
  const block = engine.slice(engine.indexOf('if (result.status == SyncOperationStatus.applied)'),engine.indexOf('pushed++;'));
  includes(block,['database.transaction(()','database.markSyncResult(','_applyRemote(result.remote!']);
  assert.ok(block.indexOf('database.transaction(()') < block.indexOf('database.markSyncResult('));
});
check('Address wire fields do not contain local cache identity metadata', () => {
  includes(addressSender,["data: command['fields']","Uri.encodeComponent(id as String)"]);
  assert.ok(!commands.includes('.post<') && !commands.includes('.patch<') && !commands.includes('.delete('));
});
check('Cancellation and certificate errors never become offline fallbacks', () => {
  includes(helpers, ['e.type != DioExceptionType.cancel', 'e.type != DioExceptionType.badCertificate']);
  includes(addressSender,['error.type == DioExceptionType.cancel','error.type == DioExceptionType.badCertificate',"_review(op, 'address_remote_state_requires_review')"]);
  includes(commerceSender,['DioExceptionType.cancel','DioExceptionType.badCertificate','commerce_remote_state_requires_review']);
});
check('Order reads enforce selected company and response ID', () => {
  includes(scoped, ['order_actor_company_or_id_mismatch', "'orders:read:any'", '(expectedId != null && id != expectedId)']);
  includes(commerce, ['_validateOrderRow(result, expectedId: id)', '(row[\'company_id\'] ?? row[\'companyId\']) == company']);
});
check('Order list cache preserves detailed metadata and pending operations', () => {
  const block = commerce.slice(commerce.indexOf('_loadOrders('), commerce.indexOf('_orderImpl('));
  includes(block, ['hasOutstandingSyncOperation(', "...?local.getScoped('order', scope, id)", '...row']);
});
check('Order detail retains pending local state', () => {
  const block = commerce.slice(commerce.indexOf('_loadOrder('), commerce.indexOf('_invoicePdfImpl('));
  includes(block, ['hasOutstandingSyncOperation(', 'return previous ?? result', 'final merged = {...?previous, ...result}']);
});
check('Mutation requires an existing current-company order', () => {
  includes(commerce, ['load_order_in_current_company_before_mutation', "existing['company_id'] ?? existing['companyId']", "existing['recognition_policy'] == 'on_receipt_v1'", 'customer_receipt_required']);
});
check('Shipment ID cannot overwrite the order identity', () => {
  includes(commerce, ['shipment_order_mismatch', "'shipment': result", "'id': id", "'shipment_status': result['status'] ?? value", 'order_id_mismatch']);
});
check('Repeated identical pending status does not add another outbox row', () => {
  includes(commerce, ['current[field] == value', 'hasOutstandingSyncOperation(', 'return current', "requestHash: 'order:$scope:$id:$field:$value'"]);
});
check('Invoice downloads respect the current company boundary', () => {
  includes(scoped, ['_requireSelectedCompany(c)', 'invoice_company_mismatch']);
  includes(commerce, ['Uri.encodeComponent(companyId)', 'Uri.encodeComponent(invoiceId)', 'Empty invoice file']);
});
check('Providers rebuild on account company and warehouse changes', () => {
  const providers = root.slice(root.indexOf('final addressesProvider'));
  for (const text of ['ref.watch(sessionProvider)', 'ref.watch(selectedCompanyProvider)', 'ref.watch(selectedWarehouseProvider)']) assert.ok(providers.split(text).length >= 4);
});
check('Checkout has one retained public method and one moved implementation', () => {
  includes(root, ['checkout({', '_checkoutImpl(']);
  includes(checkout, ['_checkoutImpl({', "'recognitionPolicy': 'on_receipt_v1'", "operationId: idempotencyKey"]);
  assert.ok(!checkout.includes(' checkout({'));
});
console.log(JSON.stringify({ mode: 'static_source_contracts_only', behavioral_acceptance: false, opened_database: false, checks, passed: checks.every((item) => item.passed) }, null, 2));
if (checks.some((item) => !item.passed)) process.exitCode = 1;

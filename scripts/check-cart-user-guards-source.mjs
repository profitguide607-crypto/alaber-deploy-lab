import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const read=p=>readFileSync(new URL(`../${p}`,import.meta.url),'utf8');
const root=read('app/lib/features/cart/commerce_repository.dart');
const scope=read('app/lib/features/cart/commerce_cart_scope.dart');
const ops=read('app/lib/features/cart/commerce_cart_operations.dart');
const checkout=read('app/lib/features/cart/commerce_checkout_remote.dart');
const localCheckout=read('app/lib/features/cart/commerce_local_checkout.dart');
const users=read('app/lib/features/account/local_user_admin_repository.dart');
const owner=read('app/lib/features/account/local_user_admin_scope.dart');
const auth=read('app/lib/core/session/local_auth_service.dart');
const session=read('app/lib/core/session/session_providers.dart');
const sender=read('app/lib/core/sync/commerce_sync_transport.dart');
const commands=read('app/lib/features/cart/commerce_cart_commands.dart');
const ack=read('app/lib/core/database/local_database_commerce_outbox.dart');
const engine=read('app/lib/core/sync/sync_engine.dart');
const checks=[];
const has=(s,x)=>x.forEach(v=>assert.ok(s.replace(/\s+/g,'').includes(v.replace(/\s+/g,'')),v));
function check(name,work){try{work();checks.push({name,passed:true});}catch(e){checks.push({name,passed:false,error:e.message});}}
check('Cart read and all mutation entry points use shared guarded work',()=>{
 has(root,['_cartWork(_cartImpl, write: false)','_cartWork(','_checkoutImpl(']);
 for(const method of ['addToCart','setQuantity','remove','localCheckout']) assert.ok(new RegExp(`\\b${method}\\(`).test(ops));
 assert.ok((ops.match(/_cartWork\(/g)||[]).length===4);
 has(root,['write: true','companyId: companyId','warehouseId: warehouseId']);
});
check('Remote and local checkout implementations are private and remain single implementations',()=>{
 has(checkout,['_checkoutImpl({']);has(localCheckout,['_localCheckoutImpl({']);
 assert.ok(!/\slocalCheckout\(/.test(localCheckout));
 assert.ok(!/\scheckout\(/.test(checkout));
});
check('Cart quiet refresh receives its own nested context guard',()=>{
 has(root,['_cartWork(() => _loadCart(scope), write: false)','_scope(local) != scope']);
});
check('Cart authority is re-read from persisted principal or visitor policy',()=>{
 has(scope,["store.get('session_user', session.id)","saved['id'] != session.id",'VisitorIdentity(store).session()',"database.syncMetadata('local_session_user_id')",'_freshCartActor()']);
});
check('Selected company warehouse and permission are checked at persistence boundary',()=>{
 has(scope,['runRepositoryWork(_ref,','_withCheckoutClaim(work)','isAllowed:', 'companyId != company','warehouseId != warehouse','selectedWarehouseProvider) == warehouse','!user.isActive','user.mustChangePassword',"'orders:create'","'orders:write'","'screen:cart'"]);
});
check('Cart reads exactly one account-company-warehouse scope',()=>{
 has(root,["final cached = local.listScoped('cart_line', scope)"]);
 assert.ok(!root.includes('_allCartRows('));
});
check('Unauthorized reads are not silently converted to empty cart',()=>{
 const block=root.slice(root.indexOf('_cartImpl() async'),root.indexOf('Future<void> _addToCartImpl'));
 has(block,['if (!_offline(e)) rethrow']);
 assert.ok(!/on DioException\s*\{/.test(block));
});
check('Full cart response validated before refresh transaction',()=>{
 const block=root.slice(root.indexOf('_loadCart(String scope)'),root.indexOf('Future<void> _addToCartImpl'));
 assert.ok(block.indexOf('_validateCartResponse(rows)')<block.indexOf('local.database.transaction('));
 has(scope,['cart_response_scope_or_shape_mismatch',"row['owner_account_id']","row['warehouse_id'] ?? row['warehouseId']",'!ids.add(id)']);
});
check('Cart set acknowledgements and full response cache are atomic',()=>{
 has(root,['_validateCartResponse(rows)','local.database.transaction(()']);
 has(engine,['database.transaction(()','database.markSyncResult(','database.applyCommerceAcknowledgement(']);
});
check('Delete URL encodes ID and requires an existing scoped line',()=>{
 has(sender,["Uri.encodeComponent(c['variantId'] as String)"]);
 has(commands,['cart_line_not_in_current_scope']);
});
check('Cancellation and certificate failure cannot become offline cart fallback',()=>{
 has(sender,['DioExceptionType.cancel','DioExceptionType.badCertificate','commerce_remote_state_requires_review']);
});
check('Newer outstanding mutations are not rolled back by an older rejection',()=>{
 has(commands,['_requireSettledCommerce(local, actor)']);
 assert.ok(!commands.includes('_restore('));
 has(ack,["row['version'] == entry.value",'!commerceEntityUnsettled(']);
});
check('Caller checkout snapshot copied before entering guarded asynchronous work',()=>{
 const block=root.slice(root.indexOf('Future<Map<String, dynamic>> checkout('),root.indexOf('String newIdempotencyKey()'));
 has(block,['jsonDecode(jsonEncode(expectedItems))','idempotencyKey.length < 16','idempotencyKey.length > 128']);
 assert.ok(block.indexOf('jsonDecode(jsonEncode(expectedItems))')<block.indexOf('return _cartWork('));
});
check('Checkout response validated before every successful response return',()=>{
 has(sender,["result['id'] is! String","result['company_id'] != company",'checkout_acknowledgement_requires_review']);
});
check('Checkout acknowledgement original placeholder projection and cleanup atomic',()=>{
 has(engine,['database.transaction(()','database.applyCommerceAcknowledgement(']);
 has(ack,['confirmed != op.entityId',"deleteEntity('order', op.entityId)",'versions.entries']);
});
check('Checkout clears only unchanged reviewed line versions without a newer pending mutation',()=>{
 has(ack,["row['version'] == entry.value","!commerceEntityUnsettled('cart_line', entityId)"]);
 has(checkout,['final cartVersions = <String, int>']);
});
check('Recognition policy idempotency and address quarantine not relaxed',()=>{
 has(checkout,["'recognitionPolicy': 'on_receipt_v1'",'operationId: idempotencyKey','_assertAddressSettled(local, addressId)']);
 has(sender,["'Idempotency-Key': op.id"]);
 has(localCheckout,["'recognition_policy': 'on_receipt_v1'",'local.database.transaction(()']);
});
check('Cart provider refreshes on actor company warehouse and sync settlement',()=>{
 const block=root.slice(root.indexOf('final cartProvider'),root.indexOf('final ordersProvider'));
 has(block,['ref.watch(sessionProvider)','ref.watch(selectedCompanyProvider)','ref.watch(selectedWarehouseProvider)','ref.watch(syncDataRevisionProvider)']);
});
check('Local admin public facade guards list create update and activation',()=>{
 has(owner,['class LocalUserAdminRepository extends _LocalUserAdminImplementation','runRepositoryWork(_ref, work,']);
 for(const method of ['listForCompany','create','update','setActive']) assert.ok(owner.includes(`super.${method}(`));
});
check('No anonymous disk-owner fallback and owner must belong to selected active company',()=>{
 has(owner,['!user.isWorkspaceOwner','user.mustChangePassword','selectedCompanyProvider) != companyId',"fresh['is_local_admin'] == true","fresh['is_guest'] != true","company['is_active'] != 0"]);
 assert.ok(!users.includes("?.id ?? database.syncMetadata('local_session_user_id')"));
});
check('Owner and database snapshot rechecked around password awaits',()=>{
 has(owner,['_assertAuthorizedContext(', 'context.actorSnapshot','context.fence','database.networkFenceToken','assertCurrent: () =>']);
 has(auth,['assertCurrent();','await _argon.deriveKeyFromPassword','await _storage.writeLocalCredential(key,']);
 assert.ok((auth.match(/assertCurrent\(\);/g)||[]).length===3);
});
check('New user and credential pointer published in guarded local transaction',()=>{
 const block=users.slice(users.indexOf('Future<Map<String, dynamic>> create('),users.indexOf('Future<Map<String, dynamic>> update('));
 has(block,['_stagePassword(context, id, password)','context.store.database.transaction(()','_assertUniqueEmail(context.store, normalizedEmail)',"'local_credential_id': credential"]);
 assert.ok(block.indexOf('_stagePassword(')<block.indexOf('context.store.database.transaction('));
});
check('Target snapshot unique email and last-manager rules checked again at final update',()=>{
 has(users,['jsonEncode(fresh) != targetBefore','local_user_changed_during_edit','_assertUniqueEmail(context.store, nextEmail, exceptId: userId)','users: context.store.list(\'session_user\')','_protectLastManager(']);
});
check('Guest policy update and its audit are in one guarded transaction',()=>{
 const block=users.slice(users.indexOf('if (userId == guestPolicyId)'),users.indexOf("final current = context.store.get('session_user', userId)"));
 has(block,['context.store.database.transaction(()','_assertAuthorizedContext(context, companyId)','identity.updatePolicy(']);
});
check('Cloud cached profiles cannot be converted into local user accounts',()=>{
 has(users,['cloud_user_requires_cloud_admin',"current['local_only'] != true","user['local_only'] == true"]);
});
check('Mutable permission lists frozen before asynchronous admin work',()=>{
 has(owner,['List<String>.unmodifiable(permissions)']);
 assert.ok((owner.match(/List<String>\.unmodifiable\(permissions\)/g)||[]).length===2);
});
check('Staged passwords do not overwrite an active identifier-keyed credential',()=>{
 const block=auth.slice(auth.indexOf('Future<String> stagePassword('),auth.indexOf('Future<bool> hasCredential'));
 has(block,["'credential-v1:$userId:",'Random.secure()', 'writeLocalCredential(key,']);
 assert.ok(!users.includes('rememberVerifiedPassword('));
});
check('Login uses only committed credential pointer or explicit legacy fallback',()=>{
 has(session,["user.first['local_credential_id']?.toString() ?? identifier",'auth.hasCredential(key)','auth.verify(key, password)','jsonEncode(fresh) != snapshot','ambiguous_login_identifier',"item['login_identifier']"]);
});
check('Self password flow publishes a new pointer only after current-context checks',()=>{
 const block=session.slice(session.indexOf('Future<SessionUser> _changeLocalPassword('),session.indexOf('void expireSession()'));
 has(block,['stagePassword(', 'assertCurrent: assertCurrent',"'local_credential_id': key",'database.transaction(()','local_password_context_changed']);
});
check('No plaintext or password hash written to SQLite user mutation payloads',()=>{
 assert.ok(!/\[\s*['"]password(?:_hash)?['"]\s*\]\s*=|['"]password_hash['"]\s*:/.test(users));
 has(auth,['_storage.writeLocalCredential(key,']);
});
check('One in-flight checkout claim per live database and scope, always released',()=>{
 has(scope,['Expando<Set<String>>','_checkoutClaims[database]','claims.add(key)','checkout_already_in_progress','finally','claims.remove(key)']);
 has(root,['checkout: true']); has(ops,['checkout: true']);
});
console.log(JSON.stringify({mode:'static_source_contracts_only',opened_database:false,behavioral_acceptance:false,executed_business_transactions:false,checks,passed:checks.every(x=>x.passed)},null,2));
if(checks.some(x=>!x.passed)) process.exitCode=1;

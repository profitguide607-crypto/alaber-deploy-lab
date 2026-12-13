import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const read=p=>readFileSync(new URL(`../${p}`,import.meta.url),'utf8');
const cart=read('app/lib/features/cart/commerce_cart_commands.dart');
const checkout=read('app/lib/features/cart/commerce_checkout_remote.dart');
const root=read('app/lib/features/cart/commerce_repository.dart');
const protocol=read('app/lib/core/sync/commerce_outbox_protocol.dart');
const sender=read('app/lib/core/sync/commerce_sync_transport.dart');
const transport=read('app/lib/core/sync/dio_sync_transport.dart');
const engine=read('app/lib/core/sync/sync_engine.dart');
const runtime=read('app/lib/core/sync/sync_providers.dart');
const local=read('app/lib/core/database/local_database_commerce_outbox.dart');
const server=read('server/src/commerce/cart-mutation.ts');
const service=read('server/src/commerce/checkout-order.ts')+read('server/src/commerce/commerce.service.ts');
const controller=read('server/src/commerce/commerce.controller.ts');
const generic=read('server/src/sync/commerce-sync-applier.ts');
const checks=[];
const compact=s=>s.replace(/\s+/g,'');
const has=(s,a)=>a.forEach(x=>assert.ok(compact(s).includes(compact(x)),x));
function check(name,fn){try{fn();checks.push({name,passed:true});}catch(e){checks.push({name,passed:false,error:e.message});}}
check('Cart repository and checkout never send HTTP writes',()=>{
 for(const text of [cart,checkout]) { assert.ok(!/\.post[<(]|\.delete\(|\.patch[<(]/.test(text)); assert.ok(!text.includes('dioProvider') && !text.includes('Dio(')); }
 has(cart,['putAndQueueAtomic(','runOperation(operationId)']);
 has(checkout,['putAndQueueAtomic(','_dispatchCommerce(idempotencyKey)']);
});
check('One engine transport branch handles cart and new checkout before generic sync',()=>{
 has(transport,["operation.entityType == 'cart_line'",'CommerceSyncTransport(']);
 assert.ok(transport.indexOf("operation.entityType == 'cart_line'")<transport.indexOf("'/sync/push'"));
});
check('Existing cart and order endpoints reused, no parallel public routes',()=>{
 has(sender,["'/cart/items'","'/cart/items/${Uri.encodeComponent(c['variantId'] as String)}'","'/orders'"]);
 for(const route of ["@Put('cart/items')","@Delete('cart/items/:variantId')","@Post('orders')"]) assert.equal(controller.split(route).length,2);
});
check('Canonical command fingerprint and actor bind exact reviewed body',()=>{
 has(protocol,["cart='cart-outbox-v1'","checkout='checkout-outbox-v1'",'sha256.convert(utf8.encode(jsonEncode(value)))',"c['expectedRevision']"]);
 has(sender,["c['actorId'] != owner","payload['owner_account_id'] != owner",'op.requestHash != CommerceOutboxProtocol.fingerprint(c)']);
});
check('Stable cart keys and original checkout key frozen in outbox',()=>{
 has(cart,["newId('cart-op')",'operationId: operationId','requestHash: CommerceOutboxProtocol.fingerprint(command)']);
 has(checkout,['operationId: idempotencyKey','requestHash: CommerceOutboxProtocol.fingerprint(command)']);
});
check('New mutation requires a fresh server cart revision',()=>{
 has(cart,['_cartRevisionForMutation(', '_requireSettledCommerce(local, actor)','cart_revision_refresh_required']);
 has(root,["response.headers.value('x-cart-revision')",'CommerceOutboxProtocol.revision(revision)']);
});
check('Snapshot GET reads rows and revision in one read transaction',()=>{
 has(server,["db.exec('BEGIN')",'const rows=read();const revision=cartRevision(db,userId)',"db.exec('ROLLBACK')"]);
 has(controller,['FastifyReply',"response.header('X-Cart-Revision',snapshot.revision)"]);
});
check('Browser can read revision without widening allowed origins',()=>{
 const cors=read('server/src/http/security-config.ts');
 has(cors,["exposedHeaders:['X-Cart-Revision']",'origin: origins.length ? origins : LOCAL_ORIGINS','credentials: false']);
});
check('Cart server validates key actor action context and bounded quantity before write',()=>{
 has(server,['c.actorId!==userId',"!['set','delete'].includes(c.action)",'quantity>100','cartFingerprint(c)','c.requestHash!==hash']);
 assert.ok(server.indexOf('c.requestHash!==hash')<server.indexOf("db.exec('BEGIN IMMEDIATE')"));
});
check('Cart idempotency acknowledgement and mutation one existing database transaction',()=>{
 has(server,["db.exec('BEGIN IMMEDIATE')",'FROM idempotency_records WHERE scope=? AND idempotency_key=?','const rows=write()','INSERT INTO idempotency_records','UPDATE idempotency_records SET response_json']);
 assert.ok(server.indexOf('FROM idempotency_records WHERE scope=?')<server.indexOf('const rows=write()'));
 assert.ok(!/new Database|CREATE TABLE|ALTER TABLE|\bawait\b/.test(server));
});
check('Lost acknowledgement returns recorded response before checking current cart',()=>{
 const part=server.slice(server.indexOf('export function mutateCart'));
 assert.ok(part.indexOf('if(prior)')<part.indexOf('if(cartRevision(db,userId)'));
 has(part,['prior.request_hash!==hash','JSON.parse(prior.response_json)']);
});
check('Cart CAS binds row context quantities and latest operation marker',()=>{
 has(server,['cart?.company_id','cart?.warehouse_id','ORDER BY variant_id','ORDER BY rowid DESC LIMIT 1','last?.idempotency_key']);
 has(server,['cartRevision(db,userId)!==c.expectedRevision','Cart changed; refresh and review']);
});
check('Generic old cart/checkout writes are stopped for review, not replayed',()=>{
 has(generic,['cart_outbox_requires_canonical_endpoint_and_legacy_review','legacy_checkout_requires_canonical_endpoint_and_review']);
 const part=generic.slice(generic.indexOf('private cartLine('),generic.indexOf('private order('));
 assert.ok(!part.includes('this.commerce.setCartItem('));
 has(sender,['legacy_commerce_delivery_requires_review']);
});
check('Historical IDs hashes and payloads not rewritten by local queue review helper',()=>{
 for(const m of local.matchAll(/UPDATE sync_operations SET ([^']*?) WHERE/g)) assert.ok(!/(operation_id|request_hash|payload_json|entity_id)=/.test(m[1]));
 has(local,['commerceNeedsReview','status<>?',"scope.startsWith('account=$actor;')"]);
});
check('Any unresolved cart/checkout including conflict and dead letter blocks a new intent',()=>{
 has(local,["entity_type IN ('cart_line','order') AND status<>?",'SyncOperationStatus.applied']);
 has(cart,['_requireSettledCommerce(local, actor)','commerce_delivery_requires_review']);
 has(checkout,['_requireSettledCommerce(local, actor)']);
});
check('Local-only cart never queues a cloud command',()=>{
 const part=cart.slice(cart.indexOf('if (_usesLocalCommerce)'),cart.indexOf('final revision = await'));
 has(part,["'local_only': true",'local.put(']);
 assert.ok(!part.includes('putAndQueueAtomic'));
});
check('Targeted UI send uses same runtime and cannot pull or drain unrelated operations',()=>{
 has(runtime,['runOperation(String id)','_start(id)','runOnce(operationId: id)']);
 has(engine,['database.pendingCommerceOperation(operationId)','if (operationId != null)','pulled: 0']);
});
check('Disabled sync quarantine and maintenance stay effective for targeted sends',()=>{
 has(runtime,['!networkAllowed','database.isMaintenanceActive','database.requiresRestoreReview']);
 has(engine,['database.isMaintenanceActive','database.requiresRestoreReview']);
});
check('Conditional claim prevents competing current workers from sending the same row',()=>{
 has(local,['claimCommerceSyncSend(', 'AND status IN (?,?)','SELECT changes() AS n']);
 has(engine,['database.claimCommerceSyncSend(operation.id)']);
});
check('Queue entries for another actor company or warehouse are deferred without sending',()=>{
 has(runtime,['canPushOperation:',"command['actorId'] == actor?.id","command['companyId'] == company","command['warehouseId'] == warehouse"]);
 has(engine,['canPushOperation?.call(operation) == false']);
});
check('Response owner context and row quantity validated before cart applied',()=>{
 has(sender,["body['owner_user_id'] != owner","body['company_id'] != company","body['warehouse_id'] != warehouse",'cart_acknowledgement_content_mismatch','cart_acknowledgement_scope_mismatch']);
});
check('Network errors carry no request URL body or transport message into outbox',()=>{
 has(sender,['commerce_send_not_confirmed','commerce_remote_state_requires_review','DioExceptionType.cancel','DioExceptionType.badCertificate']);
 assert.ok(!sender.includes('error.message')&&!sender.includes('error.toString()'));
});
check('Checkout retains exact full request and cart versions before any network send',()=>{
 has(checkout,["'_commerce_command': command","'_reviewed_versions': cartVersions",'cartRevision','reviewedItems','reviewedPrice']);
 assert.ok(checkout.indexOf('putAndQueueAtomic(')<checkout.lastIndexOf('_dispatchCommerce(idempotencyKey)'));
});
check('Same checkout key cannot silently change coupon currency address or items',()=>{
 has(checkout,["wire['quoteCurrency'] != quoteCurrency","wire['couponCode'] != couponCode","['addressId'] != addressId",'checkout_key_requires_review','expectedItems']);
});
check('Server order idempotency lookup precedes CAS so confirmed replay does not re-create a consumed cart',()=>{
 const part=service.slice(service.indexOf('  checkout('),service.indexOf('  orders('));
 assert.ok(part.indexOf('if(previous)')<part.indexOf('cartRevision(this.db,userId)!==expectedCartRevision'));
 has(part,['JSON.stringify({legacyHash,expectedCartRevision})','expectedCartRevision']);
 assert.ok(!part.includes('for (const item of reviewedItems) this.setCartItem'));
});
check('Reviewed checkout items must match existing server cart rather than reconstruct it',()=>{
 has(service,['assertReviewedCart({reviewedPrice,reviewedItems','offlineReplay:!expectedCartRevision&&!!reviewedItems']);
 assert.ok(!service.includes('for (const item of reviewedItems) this.setCartItem'));
});
check('Old approved order fingerprint basis retained when revision absent',()=>{
 has(service,['const legacyHash=createHash','expectedCartRevision?createHash',':legacyHash;']);
});
check('Checkout ack original placeholder and unchanged cart cleanup share engine transaction',()=>{
 has(engine,['database.transaction(()','database.markSyncResult(','database.applyCommerceAcknowledgement(']);
 has(local,["'idempotency_key': op.id",'confirmed != op.entityId',"row['version'] == entry.value","!commerceEntityUnsettled('cart_line', entityId)"]);
});
check('After checkout next intent requires fresh revision and cannot reuse consumed snapshot',()=>{
 has(local,["setSyncMetadata('cart_revision_v1:$actor', '')"]);
});
check('Pending checkout UI never reports confirmed success or a zero final total',()=>{
 const ui=read('app/lib/features/cart/cart_checkout_panel.dart')+read('app/lib/features/cart/cart_checkout_review.dart');
 has(ui,["pending ? 'حُفظ الطلب بانتظار التأكيد'",'لم يُؤكد من الخادم بعد','commerce_delivery_requires_review']);
});
check('Receipt recognition policy address holds and original authenticated endpoints retained',()=>{
 has(checkout,["'recognitionPolicy': 'on_receipt_v1'",'_assertAddressSettled(local, addressId)']);
 has(controller,['@UseGuards(AccessTokenGuard)','owner!==request.userId']);
});
console.log(JSON.stringify({mode:'static_source_contracts_only',opened_database:false,business_transactions_executed:false,behavioral_acceptance:false,checks,passed:checks.every(x=>x.passed)},null,2));
if(checks.some(x=>!x.passed))process.exitCode=1;

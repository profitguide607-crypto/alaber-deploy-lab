import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const read = p => readFileSync(new URL(`../${p}`,import.meta.url),'utf8');
const commands = read('app/lib/features/cart/commerce_address_commands.dart');
const reads = read('app/lib/features/cart/commerce_addresses_orders.dart');
const protocol = read('app/lib/core/sync/address_outbox_protocol.dart');
const sender = read('app/lib/core/sync/address_sync_transport.dart');
const transport = read('app/lib/core/sync/dio_sync_transport.dart');
const engine = read('app/lib/core/sync/sync_engine.dart');
const providers = read('app/lib/core/sync/sync_providers.dart');
const db = read('app/lib/core/database/local_database_address_outbox.dart');
const server = read('server/src/commerce/address-mutation.ts');
const service = read('server/src/commerce/commerce.service.ts');
const controller = read('server/src/commerce/commerce.controller.ts');
const sync = read('server/src/sync/commerce-sync-applier.ts');
const checkout = read('app/lib/features/cart/commerce_checkout_remote.dart');
const root = read('app/lib/features/cart/commerce_repository.dart');
const checks=[];
const has=(s,items)=>items.forEach(x=>assert.ok(s.includes(x),x));
function check(name,fn){try{fn();checks.push({name,passed:true});}catch(e){checks.push({name,passed:false,error:e.message});}}
check('Repository address writes only enqueue, never send REST or sync',()=>{
 has(commands,['_queueAddress(', 'local.database.putAndQueueAtomic(',"operationId: AddressOutboxProtocol.newId('addr-op')"]);
 assert.ok(!/\.post[<(]|\.patch[<(]|\.delete\(|syncRuntimeProvider/.test(commands));
 assert.ok(!reads.includes('_addAddressImpl('));
});
check('One address transport branch precedes generic sync POST',()=>{
 assert.ok(transport.indexOf("operation.entityType == 'address'")<transport.indexOf("'/sync/push'"));
 has(transport,['AddressSyncTransport(_dio, _currentActorId).push(operation)']);
});
check('Canonical sender retains existing address endpoints only',()=>{
 has(sender,["'/addresses'","'/addresses/${Uri.encodeComponent(id as String)}'",'dio.post<','dio.patch<','dio.delete<']);
 assert.ok(!sender.includes('/sync/push'));
 assert.equal((controller.match(/@Post\('addresses'\)/g)||[]).length,1);
});
check('Protocol actor logical id immutable key and SHA256 bind operation',()=>{
 has(protocol,["name = 'address-outbox-v1'",'Random.secure()','sha256','utf8.encode(','jsonEncode([']);
 has(sender,["op.requestHash != command['requestHash']",'AddressOutboxProtocol.fingerprint(command)',"'Idempotency-Key': op.id",'op.operation != action']);
});
check('New logical id and operation key fit inherited endpoint limits',()=>{
 has(protocol,["List.generate(20",'{0,79}',"newId(String prefix)"]);
 has(commands,["newId('addr')","newId('addr-op')"]);
 has(sender,["RegExp(r'^addr-op-[a-f0-9]{40}$')"]);
});
check('No rewritten or truncated legacy ID hash or payload',()=>{
 for (const update of db.matchAll(/UPDATE sync_operations SET ([^']*?) WHERE/g)) assert.ok(!/(?:operation_id|request_hash|payload_json|entity_id)=/.test(update[1]));
 has(sender,["legacy_address_delivery_requires_review",'SyncPushResult.conflicted']);
 assert.ok(sender.indexOf('legacy_address_delivery_requires_review')<sender.indexOf('await dio.post'));
});
check('Server generic sync refuses the old duplicate address writer',()=>{
 const block=sync.slice(sync.indexOf('  private address('),sync.indexOf('  private cartLine('));
 has(block,['throw new BadRequestException','address_outbox_requires_canonical_endpoint_and_legacy_review']);
 assert.ok(!/\.prepare\(|INSERT INTO|UPDATE customer_addresses|DELETE FROM/.test(block));
});
check('Sender owner bound before sending and rechecked after await',()=>{
 has(sender,["command['actorId'] != actor","payload['owner_account_id'] != actor",'currentActorId?.call() != actor']);
 assert.ok(sender.indexOf("command['actorId'] != actor")<sender.indexOf('await dio.post'));
});
check('Server rejects unbound actor or unsupported protocol before database transaction',()=>{
 has(server,['command.protocol !== ADDRESS_PROTOCOL','command.actorId !== userId']);
 assert.ok(server.indexOf('command.actorId !== userId')<server.indexOf("db.exec('BEGIN IMMEDIATE')"));
});
check('Untrusted body cannot set owner or local cache key on server',()=>{
 has(server,["WHERE id=? AND user_id=?",'.get(command.id, userId)','command.id,userId,fields!']);
 has(sender,["data: command['fields']"]);
});
check('Server uses existing durable ledger, not another table or database',()=>{
 has(server,['FROM idempotency_records WHERE scope=? AND idempotency_key=?','INSERT INTO idempotency_records',"const scope = `address-v1:${userId}`"]);
 assert.ok(!/new Database|CREATE TABLE|ALTER TABLE|\.open\(/.test(server));
});
check('Idempotency lookup happens inside the same transaction before mutation',()=>{
 const begin=server.indexOf("db.exec('BEGIN IMMEDIATE')");
 const lookup=server.indexOf('FROM idempotency_records WHERE scope=? AND idempotency_key=?');
 const mutation=server.indexOf('INSERT INTO customer_addresses');
 assert.ok(begin<lookup && lookup<mutation);
 has(server,['prior.request_hash !== expectedHash','JSON.parse(prior.response_json)']);
});
check('Mutation and durable acknowledgement commit atomically',()=>{
 const mutation=server.indexOf('INSERT INTO customer_addresses');
 const acknowledgement=server.indexOf('INSERT INTO idempotency_records');
 const commit=server.lastIndexOf("db.exec('COMMIT')");
 assert.ok(mutation<acknowledgement && acknowledgement<commit);
 has(server,["db.exec('ROLLBACK')"]);
 assert.ok(!/\basync\b|\bawait\b/.test(server));
});
check('Different body cannot reuse operation key',()=>{
 has(server,['command.requestHash !== expectedHash','prior.request_hash !== expectedHash',"ConflictException('Address key was reused')"]);
});
check('Create never upserts an existing or deleted address identity',()=>{
 has(server,["json_extract(response_json,'$.id')=?",'Address identifier already allocated','SELECT 1 FROM customer_addresses WHERE id=?']);
 assert.ok(!server.includes('ON CONFLICT'));
});
check('Changes require reviewed current-content revision',()=>{
 has(server,["command.expectedRevision ?? ''",'addressRevision(current) !== command.expectedRevision','Address changed; refresh and review']);
 has(commands,["revision: previous['revision'] as String?"]);
 has(sender,["'If-Match': ?command['expectedRevision']"]);
});
check('AddressDto validation reused before mutation, not replaced by unvalidated sync',()=>{
 has(server,['Object.assign(new AddressDto()','validateSync(dto, { forbidUnknownValues: true })']);
 has(controller,['@Body() body: AddressDto','@Body() body:AddressDto']);
});
check('Existing read endpoint returns revision and authenticated owner',()=>{
 has(service,["SELECT * FROM customer_addresses WHERE user_id=? ORDER BY",'.all(userId).map(publicAddress)']);
 has(server,['revision: addressRevision(row)','row.user_id']);
});
check('Server rejects old write contract rather than allocating a random replacement',()=>{
 const start=service.slice(service.indexOf('  addAddress('),service.indexOf('  cart('));
 has(start,['address-outbox-v1 upgrade required','mutateAddress(this.db']);
 assert.ok(!start.includes('randomUUID()'));
});
check('Atomic conditional address send claim prevents two current workers claiming one pending row',()=>{
 has(db,['claimAddressSyncSend(','AND status IN (?,?)','lease_until_ms=?',"SELECT changes() AS n"]);
 has(engine,['database.claimAddressSyncSend(operation.id)']);
});
check('Acknowledgement and cache projection share local transaction',()=>{
 const block=engine.slice(engine.indexOf('if (result.status == SyncOperationStatus.applied)'),engine.indexOf('pushed++;'));
 has(block,['database.transaction(()','database.markSyncResult(','version <= operation.version','_applyRemote(result.remote!, force: true)']);
});
check('Response owner id revision deletion result validated before applied',()=>{
 has(sender,["result['id'] != id","result['user_id'] != actor","result['deleted'] != true","result['revision']",'address_acknowledgement_requires_review']);
 assert.ok(sender.indexOf('address_acknowledgement_requires_review')<sender.indexOf('SyncPushResult.applied'));
});
check('Cancellation certificate and uncertain state held for review, no silent fallback',()=>{
 has(sender,['DioExceptionType.cancel','DioExceptionType.badCertificate','code == 409','code == 404',"_review(op, 'address_remote_state_requires_review')"]);
 assert.ok(!sender.includes('error.message') && !sender.includes('error.toString()'));
});
check('Dead letters and conflicts cannot disappear during address refresh',()=>{
 has(db,['addressHasUnsettledOperation','status<>?','SyncOperationStatus.applied']);
 assert.ok(reads.replace(/\s+/g,'').includes('addressHasUnsettledOperation(_scopedId(scope,id),)'));
});
check('Unsettled logical addresses blocked across scoped aliases',()=>{
 has(db,['addressNeedsDeliveryReview(',"key.startsWith('scope-v1:')",'base64Url.decode',"['id'] == id"]);
 has(commands,['_assertAddressSettled(local, id)']);
 has(checkout,['_assertAddressSettled(local, addressId)']);
});
check('No queued remote commands for local-only addresses',()=>{
 has(commands,["'local_only': true",'if (_usesLocalCommerce)',"local.put(type: 'address'"]);
 has(reads,['_usesLocalCommerce']);
});
check('Cloud address becomes visibly pending, then reloads after settlement',()=>{
 has(root,['final bool isPending','ref.watch(syncDataRevisionProvider)']);
 has(read('app/lib/features/cart/cart_checkout_panel.dart'),['address.isPending','بانتظار المزامنة']);
 has(providers,['onSettled','syncDataRevisionProvider.notifier']);
});
check('Actor/company fences and inherited maintenance quarantine remain active',()=>{
 has(providers,['identical(ref.read(sessionProvider).asData?.value, actor)','ref.read(selectedCompanyProvider) == company','isCurrent: current']);
 has(engine,['database.requiresRestoreReview','database.isMaintenanceActive','isCurrent?.call()']);
});
console.log(JSON.stringify({mode:'static_source_contracts_only',opened_database:false,executed_business_transactions:false,behavioral_acceptance:false,checks,passed:checks.every(x=>x.passed)},null,2));
if(checks.some(x=>!x.passed)) process.exitCode=1;

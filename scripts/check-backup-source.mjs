import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

// Source contract checks only: no SQLite/application import, DB or transaction.
const root = new URL('../', import.meta.url);
const source = (path) => readFileSync(fileURLToPath(new URL(path, root)), 'utf8');
const checks = [];
function check(name, work) {
  try { work(); checks.push({name, passed: true}); }
  catch (e) { checks.push({name, passed: false, error: e.message}); }
}
const snapshot = source('app/lib/core/database/local_database_snapshot.dart');
const validation = source('app/lib/core/database/local_database_snapshot_validation.dart');
const actions = source('app/lib/features/account/local_data_management_actions.dart');
const bundle = source('app/lib/features/account/sqlite_backup_bundle.dart');
const zip = source('app/lib/features/account/sqlite_backup_zip.dart');
const engine = source('app/lib/core/sync/sync_engine.dart');
const session = source('app/lib/core/session/session_providers.dart');
const maintenance = source('app/lib/core/database/local_database_maintenance.dart');
check('Real SQLite snapshot, not JSON renamed', () => {
  assert.ok(snapshot.includes('VACUUM main INTO ?'));
  assert.ok(snapshot.includes('SQLite format 3\\x00'));
  assert.ok(snapshot.includes('PRAGMA main.page_count'));
});
check('Export excludes auth/config, metadata and authenticated cache', () => {
  for (const token of ['session_user', 'connect_config', 'auth_session', 'credential']) assert.ok(snapshot.includes(token));
  for (const table of ['cache_entries', 'app_settings', 'sync_metadata']) assert.ok(snapshot.includes(`copy.execute('DELETE FROM ${table}')`));
  assert.ok(snapshot.includes('PRAGMA secure_delete=ON'));
});
check('Incoming schema, rows, JSON and integrity validated', () => {
  for (const token of ['sqlite_schema', 'table_info', 'quick_check', 'foreign_key_check', 'json_valid', '_localBackupMaxRows']) assert.ok(validation.includes(token));
  assert.ok(snapshot.includes('mode=ro&immutable=1'));
  assert.ok(snapshot.includes('transaction(()'));
});
check('Owner revalidation and idle sync before UI work', () => {
  assert.ok(actions.includes('user.isWorkspaceOwner'));
  assert.ok(actions.includes('saved == null'));
  assert.ok(actions.indexOf('waitUntilIdle()') < actions.indexOf('return await db.runMaintenanceWork(lease, work)'));
  assert.ok(actions.includes('revision != db.businessRevision'));
});
check('Saved file reopened and verified before reset authorization', () => {
  assert.ok(actions.includes('await _verifySavedSnapshot'));
  assert.ok(actions.includes('final saved = await openFile'));
  assert.ok(actions.includes("word: 'RESET'"));
  assert.ok(actions.includes('_lastBackupRevision != db.businessRevision'));
});
check('Restore quarantine gates network and sync; reset retains it', () => {
  assert.ok(snapshot.includes("setSyncMetadata('restore_review_required', 'yes')"));
  assert.ok(engine.includes('database.requiresRestoreReview'));
  assert.ok(session.includes('db?.requiresRestoreReview'));
  assert.ok(session.includes('client.interceptors.add(gate.interceptor())'));
  const gate = source('app/lib/core/networking/maintenance_network_gate.dart');
  assert.ok(gate.includes('onResponse: (response, handler)'));
  assert.ok(gate.includes('db.requiresRestoreReview'));
  assert.ok(maintenance.includes('if (preserveReview || suspendSync)'));
  assert.ok(actions.includes('resetLocalBusinessData(suspendSync: true)'));
});
check('Image completeness bound to SQLite references and SHA-256', () => {
  assert.ok(bundle.includes('verifyMedia(LocalDatabase db)'));
  assert.ok(bundle.includes('backupDigest'));
  assert.ok(bundle.includes("'externalMediaCount'"));
  assert.ok(snapshot.includes('local_json,remote_json'));
  assert.ok(actions.includes('!bundle.mediaComplete'));
});
check('Stored ZIP only, bounded metadata, CRC, names and duplicates', () => {
  for (const token of ['_preflightStoredZip', 'count > 2002', 'entries.containsKey(name)', 'CompressionType.none', 'getCrc32', 'cursor != end']) assert.ok(zip.includes(token));
  assert.ok(bundle.includes('file.compression = CompressionType.none'));
  assert.ok(!bundle.includes('ZipDecoder()'));
});
check('Snapshot memory is ephemeral and released', () => {
  const memory = source('app/lib/core/database/snapshot_memory_file.dart');
  assert.ok(memory.includes('unregisterVirtualFileSystem'));
  assert.ok(memory.includes('fillRange'));
  assert.ok(memory.includes('fs.fileData.clear()'));
  assert.ok(!/dart:io|\bFile\(/.test(memory));
});
check('Provenance review is read-only and not selective financial deletion', () => {
  const review = source('app/lib/core/database/local_database_provenance.dart');
  assert.ok(review.includes('SELECT entity_type,entity_id,payload_json'));
  assert.ok(!/DELETE|UPDATE|INSERT/.test(review));
});
check('Generation rotates on maintenance start/end and SQLite close', () => {
  const lifecycle = source('app/lib/core/database/local_database_lifecycle.dart');
  assert.ok((snapshot.match(/_networkFenceToken = Object\(\)/g) ?? []).length === 2);
  assert.ok(lifecycle.includes('_networkFenceToken = Object()'));
  const gate = source('app/lib/core/networking/maintenance_network_gate.dart');
  for (const token of ['options.extra[_stamp] = token', 'identical(token, context)', 'onError: (error, handler)', 'db.isClosed']) assert.ok(gate.includes(token));
});
check('Web workspace locks before IndexedDB; unavailable lock fails closed', () => {
  const web = source('app/lib/core/database/local_database_factory_web.dart');
  const lock = source('app/lib/core/database/web_workspace_lock.dart');
  assert.ok(web.indexOf('await acquireWebWorkspaceLock()') < web.indexOf('IndexedDbFileSystem.open'));
  for (const token of ['ifAvailable: true', "mode: 'exclusive'", 'if (lock == null)', 'isSecureContext', 'await ready.future']) assert.ok(lock.includes(token));
  assert.ok(!lock.includes('steal:'));
  assert.ok(web.includes('_opening || _activeDatabase != null'));
});
check('Web close barrier preserves persistence errors and serializes reopening', () => {
  const web = source('app/lib/core/database/local_database_factory_web.dart');
  assert.ok(web.includes('await _pendingClose'));
  assert.ok(web.indexOf('await _pendingClose') < web.indexOf('WasmSqlite3.loadFromUrlString'));
  for (const token of ['await fs.flush()', 'await fs.close()', 'sqlite.unregisterVirtualFileSystem(fs)', '_pendingClose.then<void>']) assert.ok(web.includes(token));
  assert.ok(!web.includes('_pendingClose = Future<void>.value();\n  }'));
});
check('Token refresh is fenced, offline-aware, and drained before maintenance work', () => {
  const auth = source('app/lib/core/networking/auth_interceptor.dart');
  for (const token of ['networkGate!.interceptor(refreshOnly: true)', '_validRefresh(context)', 'networkGate?.trackAuth(action)']) assert.ok(auth.includes(token));
  assert.ok(session.includes('networkGate: gate'));
  assert.ok(actions.indexOf('waitUntilAuthIdle()') < actions.indexOf('return await db.runMaintenanceWork(lease, work)'));
  assert.ok(actions.includes('Duration(seconds: 45)'));
});
check('Sync validates generation after push and pull even for custom transports', () => {
  const push = engine.indexOf('await transport.push(');
  const pull = engine.indexOf('await transport.pull(');
  const pushGate = engine.indexOf('if (!current())', push);
  const pullGate = engine.indexOf('if (!current())', pull);
  assert.ok(push >= 0 && pushGate > push && pushGate < engine.indexOf('if (result.status', push));
  assert.ok(pull >= 0 && pullGate > pull && pullGate < engine.indexOf('for (final entity', pull));
  assert.ok(engine.includes('database.releaseInterruptedSyncSend(id, previousFence)'));
  assert.ok(source('app/lib/core/database/local_database_write_guard.dart').includes('maintenance_interrupted_acknowledgement'));
  assert.ok(engine.includes('database.isClosed'));
});
check('Restore review cannot approve reconnect or mutate business records', () => {
  const report = source('app/lib/core/database/local_database_restore_review.dart');
  const ui = source('app/lib/features/account/local_data_restore_review_actions.dart');
  assert.ok(report.includes("'automaticReconnectAllowed': false"));
  assert.ok(report.includes('GROUP BY status'));
  assert.ok(!/DELETE|UPDATE|INSERT|setSyncMetadata/.test(report));
  assert.ok(ui.includes('_requireOwner(db)'));
  assert.ok(!/Dio\(|\.post\(|\.put\(|setSyncMetadata/.test(ui));
});
check('Provider disposal closes a connection opened after its cancellation', () => {
  const lifecycle = source('app/lib/core/database/local_database_lifecycle.dart');
  assert.ok(lifecycle.indexOf('ref.onDispose(') < lifecycle.indexOf('await LocalDatabase.open()'));
  assert.ok(lifecycle.includes('if (disposed)'));
  assert.ok(lifecycle.includes('database.close()'));
});
check('Public local mutation entry points guard before accessing SQLite', () => {
  const map = {
    'local_database.dart':['writeJsonCache','setSyncMetadata','setAppSetting','upsertEntityRecord','deleteEntity'],
    'local_database_sync_state.dart':['markSyncSending','markSyncResult','retrySyncOperation','markSyncRetry','recordSyncConflict','applyRemoteEntity'],
    'local_database_maintenance.dart':['resetLocalBusinessData','purgeLegacyBundledCatalogs','enqueueSyncOperation','putAndQueueAtomic','clearLocalReviewBusinessData'],
    'local_database_backup.dart':['restoreLocalBackupDocument'],
    'local_database_cache.dart':['pruneCache','deleteCache'],
  };
  for (const [file,names] of Object.entries(map)) {
    const text = source('app/lib/core/database/'+file);
    for (const name of names) {
      const at = text.indexOf('  void '+name+'(');
      assert.ok(at >= 0, name+' missing');
      const body = text.slice(text.indexOf(') {',at)+3).trimStart();
      assert.ok(body.startsWith('_assertWriteAllowed();'),file+':'+name+' unguarded');
    }
  }
});
check('Maintenance capability expires and ordinary writes cannot enter the lease', () => {
  const guard = source('app/lib/core/database/local_database_write_guard.dart');
  for (const token of ['Zone.current[_maintenanceZoneKey]', 'identical(permit.token, _maintenanceLease)', 'maintenance_capability_expired', 'local_write_blocked_during_maintenance']) assert.ok(guard.includes(token));
  assert.ok(actions.includes('db.runMaintenanceWork(lease, work)'));
});
check('Interrupted outbox release has a narrowly scoped pre-maintenance fence', () => {
  const guard = source('app/lib/core/database/local_database_write_guard.dart');
  assert.ok(guard.includes('identical(previousFence, _interruptedNetworkFence)'));
  assert.ok(guard.includes('WHERE operation_id=? AND status=?'));
  assert.ok(snapshot.includes('_interruptedNetworkFence = _networkFenceToken'));
  assert.ok(snapshot.includes('_interruptedNetworkFence = null'));
});
check('Deferred refresh and receipt acknowledgement retain commit generation', () => {
  const guard = source('app/lib/core/database/local_database_write_guard.dart');
  const support = source('app/lib/core/database/offline_repository_support.dart');
  const receipt = source('app/lib/features/orders/customer_receipt_remote.dart');
  assert.ok(guard.includes('deferred_write_generation_changed'));
  assert.ok((support.match(/database.guardDeferredWrites\(refresh\)/g) ?? []).length === 3);
  assert.ok(receipt.includes('store.database.guardDeferredWrites(() async'));
});
check('Rejected asynchronous transaction children lose write authority', () => {
  const transaction = source('app/lib/core/database/local_database_transaction.dart');
  const guard = source('app/lib/core/database/local_database_write_guard.dart');
  assert.ok(transaction.includes('if (result is Future)'));
  assert.ok(transaction.includes('permit.active = false'));
  assert.ok(guard.includes('synchronous_transaction_context_expired'));
});
check('Native owner gates precede database open and fail closed without a shadow DB', () => {
  const native = source('app/lib/core/database/local_database_factory_native.dart');
  assert.ok(native.indexOf('registerPortWithName') < native.indexOf('sqlite3.open('));
  assert.ok(native.indexOf('lock.lock(FileLock.exclusive)') < native.indexOf('sqlite3.open('));
  for (const token of ['FileMode.append', 'PRAGMA locking_mode=EXCLUSIVE', 'BEGIN EXCLUSIVE', '_closeFailed = true', '_workspaceLock?.closeSync()']) assert.ok(native.includes(token));
  assert.ok(!native.includes('blockingExclusive'));
  assert.ok(!native.includes('.delete('));
});
check('Legacy restore quarantines and metadata setter cannot self-approve reconnect', () => {
  const legacy = source('app/lib/core/database/local_database_backup.dart');
  const db = source('app/lib/core/database/local_database.dart');
  assert.ok(legacy.includes("setSyncMetadata('restore_review_required', 'yes')"));
  assert.ok(db.includes('reconnect_approval_not_implemented'));
  assert.ok(db.includes("value != 'yes'"));
});
check('Deferred contexts reject foreign database instances and expired actor predicates', () => {
  const guard = source('app/lib/core/database/local_database_write_guard.dart');
  for (const token of ['!identical(deferred.database, this)', '!identical(permit.database, this)', '_isContextCurrent(deferred)', 'context.isCurrent?.call()', '_WriteContext(this, token, current)']) assert.ok(guard.includes(token));
});
check('Repository work binds database, actor and selected company before returning', () => {
  const scope = source('app/lib/core/database/repository_write_scope.dart');
  for (const token of ['localDatabaseProvider', 'sessionProvider', 'selectedCompanyProvider', 'guardDeferredWrites(work, isCurrent: current)', 'repository_context_changed']) assert.ok(scope.includes(token));
  const guard = source('app/lib/core/database/local_database_write_guard.dart');
  assert.ok(/final result = await work\(\);\s*_assertWriteAllowed\(\);/.test(guard));
});
check('Catalogue public API and quiet refresh entrypoints have one scoped implementation', () => {
  const api = source('app/lib/features/catalog/catalog_repository.dart');
  const impl = source('app/lib/features/catalog/catalog_repository_implementation.dart');
  for (const name of ['companies','currencies','categories','warehouses','brands','products','product','_refreshCompanies','_refreshWarehouses']) assert.ok(api.includes('super.'+name+'('));
  assert.ok(api.includes('runRepositoryWork(_ref, work)'));
  assert.ok(impl.includes('class _CatalogRepositoryImplementation'));
  assert.ok(!api.includes('local.put('));
  assert.ok(source('app/lib/features/catalog/catalog_read_cache.dart').includes('on LocalWriteBlocked'));
});
check('Notifications isolate account/company cache and reject mismatched server scope', () => {
  const notifications = source('app/lib/features/notifications/notifications_repository.dart');
  const model = source('app/lib/features/notifications/notification_model.dart');
  for (const token of ['recipient_user_id', 'recipient_id', 'scope: _scope(company, actor)', 'notification_scope_mismatch', 'notification_id_mismatch', 'db.transaction(()']) assert.ok(notifications.includes(token));
  assert.ok(model.includes('recipientUserId'));
  assert.ok(notifications.includes('DioExceptionType.cancel'));
  assert.ok(notifications.includes('rows.putIfAbsent'));
});
check('Notification async public operations share a scope and local updates preserve terminal states', () => {
  const notifications = source('app/lib/features/notifications/notifications_repository.dart');
  assert.ok(notifications.includes('runRepositoryWork(_ref, work)'));
  for (const name of ['list','unreadCount','markRead','resolve']) {
    const match = notifications.match(new RegExp('Future<[^\\n]+> '+name+'\\('));
    const at = match?.index ?? -1;
    assert.ok(at >= 0 && notifications.slice(at,at+180).includes('_scoped('),name+' lacks scope');
  }
  assert.ok(notifications.includes("existing.status == 'resolved'"));
  assert.ok(notifications.includes("existing.status == 'expired'"));
});
check('Provider invalidation occurs outside the privileged maintenance callback', () => {
  assert.ok((actions.match(/var reopen = false/g) ?? []).length === 2);
  assert.ok((actions.match(/if \(reopen && mounted\) ref.invalidate\(localDatabaseProvider\)/g) ?? []).length === 2);
  assert.ok(!actions.includes('      ref.invalidate(localDatabaseProvider);'));
});
check('Notification UI excludes stale actor/company rows and superseded refresh results', () => {
  const screen = source('app/lib/features/notifications/notifications_screen.dart');
  for (const token of ['notification.recipientUserId == actor.id', '++_refreshGeneration', 'generation == _refreshGeneration', 'ref.watch(sessionProvider)', 'visibleItems.map(_tile)', 'if (!_canView(n))']) assert.ok(screen.includes(token));
});
check('Admin catalogue keeps one guarded public API with current write permission', () => {
  const admin = source('app/lib/features/catalog/catalog_admin_repository.dart');
  for (const name of ['createCategory','createProduct','products','updateProduct','drafts','recipes','images','addImage','uploadImage','updateImage','setPrice','publish','removeImage']) {
    const match = admin.match(new RegExp('Future<[^\\n]+> '+name+'\\('));
    const at = match?.index ?? -1;
    assert.ok(at >= 0 && admin.slice(at,at+350).includes('_scoped('), name+' unscoped');
  }
  assert.ok(admin.includes("'catalog:write'"));
  assert.ok(admin.includes('isAllowed: () => _canManage(companyId)'));
  assert.ok(source('app/lib/core/database/repository_write_scope.dart').includes('isAllowed?.call()'));
});
check('Storage session binds PUT, HTTPS, expiry, key, MIME and backup-compatible size', () => {
  const session = source('app/lib/features/catalog/catalog_upload_session.dart');
  for (const token of ["row['method'] != 'PUT'", "uri.scheme != 'https'", "key.startsWith(scopePrefix ?? 'catalog/$companyId/$productId/')", 'session_expired', 'headers.length != 1', 'catalogUploadMaxBytes = 4 * 1024 * 1024', 'invalid_catalogue_image_signature_or_size']) assert.ok(session.includes(token));
  assert.ok(session.includes('(public && uri.hasQuery)'));
});
check('Storage transport is credential-free, fenced, bounded and never follows redirects', () => {
  const upload = source('app/lib/features/catalog/catalog_upload_transport.dart');
  for (const token of ['runRepositoryWork(ref', 'gate.interceptor()', 'followRedirects: false', 'maxRedirects: 0', 'client.close(force: true)', 'catalog_upload_cancelled', 'CatalogUploadRejected', "headers: {'Content-Type': mimeType}"]) assert.ok(upload.includes(token));
  assert.ok(!/AuthInterceptor|SessionStorage|Bearer |Authorization/.test(upload));
});
check('Company media reuses guarded PUT and a separate scoped signing provider', () => {
  const wrapper = source('app/lib/features/payments/company_media_upload.dart');
  const transport = source('app/lib/features/catalog/catalog_upload_transport.dart');
  const controller = source('server/src/accounting/company-media.controller.ts');
  assert.ok(wrapper.includes('await putCatalogUpload('));
  assert.ok(wrapper.includes("permission: 'companies:manage'"));
  assert.ok(wrapper.includes("scopePrefix: 'company-media/$company/$purpose/$destination/'"));
  assert.ok(transport.includes("String permission = 'catalog:write'"));
  for (const token of ['COMPANY_MEDIA_SESSION_PROVIDER_URL','COMPANY_MEDIA_SESSION_PROVIDER_TOKEN',"redirect:'error'",'byteSize:body.byteSize',"url.protocol!=='https:'","session.storageKey!==storageKey"]) assert.ok(controller.includes(token));
  assert.ok(!wrapper.includes('Dio('));
});
check('Queued image sync uses injected guarded uploader, never raw Dio PUT', () => {
  const sync = source('app/lib/core/sync/dio_sync_transport.dart');
  const provider = source('app/lib/core/sync/sync_providers.dart');
  assert.ok(!sync.includes('Dio().put'));
  assert.ok(sync.includes('guarded_catalogue_uploader_required'));
  assert.ok(sync.includes('await uploader('));
  assert.ok(provider.includes('uploadQueuedCatalogImage('));
  const media = source('app/lib/features/catalog/catalog_admin_media.dart');
  assert.ok(!media.includes('Dio().put'));
  assert.ok(media.includes('await putCatalogUpload('));
});
check('Image cache uses per-image IDs and a confirmed server delete does not enqueue again', () => {
  const ops = source('app/lib/features/catalog/catalog_admin_operations.dart');
  for (const token of ['cacheId', 'pendingImageId', "_id('local-image')", '_scope']) assert.ok(ops.includes(token));
  const media = source('app/lib/features/catalog/catalog_admin_media.dart');
  const start = media.indexOf('  Future<void> _removeImage(');
  const ack = media.indexOf('.delete<void>',start);
  const queued = media.indexOf('.store.remove(',ack);
  assert.ok(ack > start && media.indexOf('return;',ack) < queued);
});
check('Local catalogue groups projections atomically and preserves real wire DTOs', () => {
  for (const file of ['catalog_admin_core.dart','catalog_admin_operations.dart','catalog_admin_media.dart','catalog_admin_pricing.dart']) assert.ok(source('app/lib/features/catalog/'+file).includes('.transaction(()'));
  const ops = source('app/lib/features/catalog/catalog_admin_operations.dart');
  assert.ok(ops.includes('data: wireBody'));
  assert.ok(!ops.includes("scope.split(':').first"));
  assert.ok(ops.includes('required String companyId'));
});
check('Upload cancellation and security errors cannot become offline writes', () => {
  const core = source('app/lib/features/catalog/catalog_admin_core.dart');
  assert.ok(core.includes('e.type != DioExceptionType.cancel'));
  assert.ok(core.includes('e.type != DioExceptionType.badCertificate'));
  const media = source('app/lib/features/catalog/catalog_admin_media.dart');
  assert.ok(media.includes('on CatalogUploadUnavailable'));
  assert.ok(!media.includes('on CatalogUploadRejected'));
  assert.ok(media.includes('final length = await file.length()'));
  assert.ok(media.includes('validateCatalogImageBytes(bytes, mimeType)'));
});
check('Inline paste and local product updates cannot bypass scope and size validation', () => {
  const core = source('app/lib/features/catalog/catalog_admin_core.dart');
  assert.ok(core.includes('_imageBody('));
  assert.ok(core.includes('validateCatalogImageBytes(bytes, mime)'));
  assert.ok(core.includes('catalogue_cached_company_mismatch'));
  assert.ok(core.includes('catalogue_product_scope_mismatch'));
});
check('Maintenance cancels and drains tracked storage transfers before privileged work', () => {
  const gate = source('app/lib/core/networking/maintenance_network_gate.dart');
  const upload = source('app/lib/features/catalog/catalog_upload_transport.dart');
  for (const token of ['registerTransfer', 'cancelTransfersForMaintenance', 'waitUntilTransfersIdle']) assert.ok(gate.includes(token));
  assert.ok(upload.includes('cancelToken: cancelToken'));
  assert.ok(upload.includes('gate.unregisterTransfer(cancelToken)'));
  assert.ok(actions.indexOf('cancelTransfersForMaintenance()') < actions.indexOf('return await db.runMaintenanceWork'));
  assert.ok(actions.indexOf('waitUntilTransfersIdle()') < actions.indexOf('return await db.runMaintenanceWork'));
});
const result = {mode:'static_source_contracts_only', behavioral_acceptance:false,
  opened_database:false, executed_business_transactions:false,
  passed:checks.every((c) => c.passed), checks};
console.log(JSON.stringify(result, null, 2));
process.exitCode = result.passed ? 0 : 1;

import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const read=p=>readFileSync(new URL(`../${p}`,import.meta.url),'utf8');
const paths={
 db:'app/lib/core/database/local_database_reconciliation.dart',
 work:'app/lib/features/account/local_operation_review_service.dart',
 ui:'app/lib/features/account/local_operation_review_actions.dart',
 receipt:'server/src/commerce/operation-receipt.ts',
 controller:'server/src/commerce/commerce.controller.ts',
 chart:'app/lib/features/accounting/chart_currency_support.dart',
 chartRoot:'app/lib/features/accounting/chart_of_accounts_repository.dart',
 currency:'server/src/accounting/account-currencies.service.ts',
 currencyController:'server/src/accounting/accounting.controller.ts',
 currencyUi:'app/lib/features/accounting/account_currency_dialog.dart',
 category:'app/lib/features/shipping/delivery_categories.dart',
 categoryUi:'app/lib/features/shipping/delivery_categories_screen.dart',
 checkout:'app/lib/features/cart/commerce_local_checkout.dart',
 cartUi:'app/lib/features/cart/cart_checkout_panel.dart',
 payment:'app/lib/features/payments/local_payment_service.dart',
 paymentScope:'app/lib/features/payments/local_payment_scope.dart',
 catalog:'app/lib/features/catalog/catalog_hub_editor_dialog.dart',
 stock:'app/lib/features/catalog/engine/catalog_stock.dart',
 dashboard:'app/lib/features/catalog/engine/catalog_engine_repository.dart',
 catalogReports:'app/lib/features/catalog/catalog_hub_reports.dart',
 search:'app/lib/features/search/search_providers.dart',
 searchUi:'app/lib/features/search/search_field.dart',
 whatsapp:'app/lib/features/connect/whatsapp_cloud.dart',
 settings:'app/lib/features/connect/connect_settings_screen.dart',
 chat:'app/lib/features/connect/connect_chat_sheet.dart',
 reports:'app/lib/features/reports/financial_reports_scope.dart',
 reportRoot:'app/lib/features/reports/financial_reports_repository.dart',
 print:'server/src/printing/business-document.ts',
 address:'app/lib/core/sync/address_sync_transport.dart',
};
const s=Object.fromEntries(Object.entries(paths).map(([k,p])=>[k,read(p)]));
const compact=x=>x.replace(/\s+/g,'');
const has=(text,...needles)=>needles.forEach(n=>assert.ok(compact(text).includes(compact(n)),n));
const checks=[];
const check=(name,fn)=>{try{fn();checks.push({name,passed:true});}catch(e){checks.push({name,passed:false,error:e.message});}};
check('Recovery module is part of the existing local database',()=>has(read('app/lib/core/database/local_database.dart'),"part 'local_database_reconciliation.dart';"));
check('Inspection covers every non-applied entity without deleting any',()=>{
 has(s.db,'SELECT * FROM sync_operations WHERE status<>? ORDER BY created_at_ms');
 assert.ok(!/DELETE\s+FROM|DROP\s+TABLE/i.test(s.db));
});
check('Canonical address eligibility binds payload owner ID action and request hash',()=>has(s.db,"owner == raw['actorId']","owner == payload['owner_account_id']","row['request_hash'] == AddressOutboxProtocol.fingerprint(c)","payload['id'] == c['id']","row['operation'] == c['action']"));
check('Canonical cart checkout eligibility validates original fingerprint',()=>has(s.db,"protocol == CommerceOutboxProtocol.cart","protocol == CommerceOutboxProtocol.checkout","row['request_hash'] == CommerceOutboxProtocol.fingerprint(c)"));
check('Legacy corrupt operations stay held and conflicts exclude retry',()=>has(s.db,'Invalid and legacy envelopes stay held','resolved_at_ms IS NULL',"'canRetry':owner == actor && canonical && !unresolved && retryState"));
check('Live leases and permanent failures do not qualify for retry',()=>has(s.db,"row['status'] == 'sending'",'lease > 0','lease < DateTime.now()',"const ['transient', 'auth']","row['failure_class'] == 'transient'"));
check('Review rejects changed state hash or unauthorized owner',()=>has(s.db,"r['hash'] == expectedHash","r['status'] == expectedStatus",'review_operation_changed_or_unauthorized'));
check('Retry audit and conditional status update are transactional',()=>{
 const retry=s.db.slice(s.db.indexOf('void authorizeCanonicalRetry'));
 has(retry,'transaction(()','recordOperationReview(','WHERE operation_id=? AND request_hash=? AND status=?');
 assert.ok(retry.indexOf('recordOperationReview(')<retry.indexOf('_database.execute('));
});
check('Retry never replaces operation key payload or hash',()=>{
 const sql=s.db.match(/UPDATE sync_operations SET[^']+/)?.[0]??'';
 has(sql,'status=?');
 assert.ok(!/SET[^]*?(payload_json|operation_id|request_hash)\s*=/i.test(sql.split(' WHERE ')[0]));
});
check('Recovery cannot clear restore quarantine or mark accepted by note',()=>{
 has(s.db,'requiresRestoreReview || isMaintenanceActive',"decision = 'inspection_only'",'automatic_reconnect');
 assert.ok(!/setSyncMetadata\s*\(|SyncOperationStatus\.applied/.test(s.db.slice(s.db.indexOf('void recordOperationReview'))));
});
check('Guarded review revalidates same database actor company and fresh owner',()=>has(s.work,'runRepositoryWork(',"!identical(ref.read(localDatabaseProvider).asData?.value,db)",'SessionUser.fromJson(row)','!identical(ref.read(sessionProvider).asData?.value,expectedActor)','ref.read(selectedCompanyProvider) != expectedCompany'));
check('Explicit retry requires live network sync and nonlocal actor',()=>has(s.work,'expectedActor.isLocalOnly','!settings.allowsNetwork','!settings.syncEnabled','db.requiresRestoreReview','runOperation('));
check('UI carries observed hash and status through typed review service',()=>has(s.ui,'localOperationReviewServiceProvider','expectedActor: user','expectedCompany: company',"row['hash']",'إغلاق دون تغيير الحالة'));
check('Receipt route is authenticated and actor comes from request only',()=>has(s.controller,'@UseGuards(AccessTokenGuard)',"@Get('commerce/recovery/:kind/:operationId')",'this.commerce.operationReceipt(req.userId,kind,id)'));
check('Receipt helper is SELECT only and validates scope kind and key',()=>{
 has(s.receipt,'Object.hasOwn(scopes,kind)','key.length<16','key.length>128','WHERE scope=? AND idempotency_key=?','`${scopes[kind]}:${actor}`');
 assert.ok(!/\b(UPDATE|INSERT|DELETE|BEGIN|COMMIT)\b/.test(s.receipt));
});
check('Receipt absence is not treated as proof of non-execution',()=>has(s.ui,'الغياب ليس دليلاً على عدم التنفيذ','لا يجيز مفتاحاً جديداً', 'وجود الإيصال لا يثبت مطابقة البيانات المحلية'));
check('Receipt does not return request body or business response',()=>{assert.ok(!s.receipt.includes('response_json')&&!s.receipt.includes('payload_json'));has(s.receipt,'automaticallySettled:false','automaticReconnectAllowed:false');});
check('Chart guards fresh actor selected company and correct read edit manage permissions',()=>has(s.chart,'runRepositoryWork(','selectedCompanyProvider',"'accounting:read'","'accounting:write'","'companies:manage'",'saved != null'));
check('Ledger currency addition reuses one ledger and validates registered active currency',()=>has(s.chart,"'currency_mode': 'multi'","'currencies': codes.toList()","'supported_currencies': codes.join(',')",'currency_not_registered','active_posting_account_required'));
check('Server currency change and audit share one transaction',()=>{
 const add=s.currency.slice(s.currency.indexOf('  add('),s.currency.indexOf('  remove('));
 has(add,'BEGIN IMMEDIATE','ON CONFLICT(account_id,currency) DO UPDATE SET is_active=1',"'ledger'","is_active=1");
 assert.ok(add.indexOf('this.accounting.audit')<add.indexOf("this.db.exec('COMMIT')"));
});
check('Generic ledger API extends existing account currency service without new table',()=>has(s.currencyController,"@Get(':companyId/accounts/:accountId/currencies')","@Post(':companyId/accounts/:accountId/currencies')","this.accountCurrencies.add(req.userId,c,'ledger',id,body.currency)"));
check('Ledger currency removal is held pending activity review',()=>has(s.currency,"if(type==='ledger')throw new ConflictException('Ledger currency removal requires reviewed activity evidence')"));
check('Currency dialog rejects context changes after loading and before saving',()=>has(s.currencyUi,'!identical(ref.read(sessionProvider).asData?.value,actor)','ref.read(selectedCompanyProvider) != company','ref.read(localDatabaseProvider).asData?.value','لا تنشئ حساباً جديداً'));
check('Account creation preserves explicit multi-currency mode',()=>has(read('app/lib/features/accounting/chart_of_accounts_dialog.dart'),"'currencyMode': 'multi'"));
check('Local fee comes from active shipping category and matching currency',()=>has(s.checkout,'DeliveryCategories.list(','onlyActive: true','c.currency == currency','category.single.feeMinor != deliveryFeeMinor','category.single.nameAr != deliveryLabel'));
check('Delivery amount added once and bounded to safe integer',()=>{
 has(s.checkout,'delivery: category.single.feeMinor',"final total = taxQuote['total_minor'] as int",'total > 9007199254740991',"'delivery_fee_minor': deliveryFeeMinor");
 const tax=read('app/lib/features/accounting/local_sales_tax.dart');
 has(tax,'BigInt.from(netProducts) + BigInt.from(netDelivery) + BigInt.from(taxes)',"'delivery_fee_minor': delivery", "'delivery_tax_minor': deliveryTax");
 assert.ok(!s.checkout.includes('final total = subtotal + category.single.feeMinor'));
});
check('Shipping writes recheck live actor DB company manage permission',()=>has(s.categoryUi,'_writeAllowed(','SessionUser.fromJson(saved)',"'companies:manage'",'store.database','identical(ref.read(sessionProvider).asData?.value,actor)'));
check('Shipping source rejects unknown currencies and unsafe amount',()=>has(s.category,'feeMinor > 9007199254740991','currency_not_registered',"store.list('currency')"));
check('Cart uses authoritative shipping categories rather than distance-based quotes',()=>{
 has(s.cartUi,'approvedDeliveryCategoriesProvider','c.currency == widget.currency','category.feeMinor','quote == null');
 assert.ok(!s.cartUi.includes('distanceKm:')&&!s.cartUi.includes('deliveryPolicyProvider'));
 const repository=read('app/lib/features/shipping/delivery_categories_repository.dart');
 has(repository,'DeliveryCategories.list(','server_shipping_requires_connection','No fallback to device-managed prices');
});
check('Cloud checkout replaces blanket fee block only with explicit server quote review',()=>{
 const review=read('app/lib/features/cart/cart_checkout_review.dart');
 has(review,'await _reviewCloudQuote(','reviewedCloudQuote: reviewedCloudQuote','الإجمالي النهائي','اعتماد هذا المبلغ وإرسال الطلب');
 has(read('server/src/commerce/checkout-order.ts'),'reviewedQuoteHash!==plan.quoteHash','Invoice differs from reviewed checkout quote');
});
check('Payment asynchronous admin submit and review use guarded scope',()=>has(s.paymentScope,'runRepositoryWork(','SessionUser.fromJson(saved)',"'companies:manage'","'payments:write'",'super.submit(','super.review('));
check('Payment publication honors supported currencies and pending proof is not settlement',()=>has(s.payment,"ledger['supported_currencies']","ledger['account_type'] == 'asset'",'only an authorized review posts a receipt'));
check('Catalog editor exposes existing brand and attributes with duplicate-key validation',()=>has(s.catalog,'_brand.text.trim()','attributes: _parseAttributes()','out.containsKey(key)','الخصائص والأبعاد'));
check('Inventory totals separated by company and currency with mixed aggregate refusal',()=>has(s.stock,'journalCurrencyTotals({String? companyId})',"row['company_id'] != companyId",'out.putIfAbsent(currency',"throw StateError('currency_selection_required')", "row['currency'] != currency"));
check('Dashboard does not accidentally call mixed-currency numeric getters',()=>{
 const dash=s.dashboard.slice(s.dashboard.indexOf('Map<String, dynamic> dashboard('));
 has(dash,"'journalByCurrency': totals",'totals.length == 1');
 assert.ok(!dash.includes('stock.journalTotalDebit')&&!dash.includes('stock.journalTotalCredit'));
});
check('Catalog accounting UI labels every account balance by currency',()=>has(s.catalogReports,'journalCurrencyTotals(companyId: _companyId)','currency: currency','العملة: ${balance.key}','${e.value} ${balance.key}'));
check('Search service callback expires on provider database actor company warehouse changes',()=>has(s.search,'!ref.mounted','db.isClosed','!identical(ref.read(localDatabaseProvider).asData?.value,db)','!identical(ref.read(sessionProvider).asData?.value,user)','selectedWarehouseProvider'));
check('Search selection rechecks actor and permission after options are rendered',()=>has(s.searchUi,'!identical(_suggestionActor,ref.read(sessionProvider).asData?.value)','service.canRead?.call(widget.topic) != true','hit.topic != widget.topic','warehouse == ref.read(selectedWarehouseProvider)'));
check('WhatsApp replies contain no fixed refund promise operating hours or shipping ETA',()=>{for(const phrase of ['1–3 أيام','خلال 7 أيام','9 صباحاً حتى 6','خلال دقائق'])assert.ok(!s.whatsapp.includes(phrase));has(s.whatsapp,'المحادثة وحدها لا تؤكد إنشاء الطلب أو الدفع');});
check('WhatsApp public handoff validates number and respects network disable',()=>has(s.chat,'!ref.read(networkSettingsProvider).allowsNetwork',"Uri.https('wa.me'",'RegExp(r\'^[1-9][0-9]{7,14}$\')'));
check('Meta setup limitation is explained in existing settings not duplicate screen',()=>has(s.settings,"part 'connect_settings_steps.dart';",'رقم المالك ليس ربط Meta كاملاً','اعتمادات الخادم'));
check('Financial reports guard all requested companies and require one report currency',()=>has(s.reports,'runRepositoryWork(','companies.every(',"'reports:read'",'List<String>.unmodifiable(companyIds)','report_scope_and_currency_required','super.exportReport('));
check('CSV sanitizer includes control-prefixed formulas and transport cancellations never become offline cache',()=>has(s.reportRoot,"RegExp(r'^[\\s\\x00-\\x1f]*[=+\\-@]')",'DioExceptionType.cancel','DioExceptionType.badCertificate'));
check('Business document title box added without altering numerical totals',()=>has(s.print,"roundedRect(LEFT,y,WIDTH,40,9)","input.title,LEFT+10,y+9,WIDTH-20,19"));
check('Address retries never forward owner headers through HTTP redirects',()=>has(s.address,'followRedirects: false','maxRedirects: 0'));
const passed=checks.every(c=>c.passed);
console.log(JSON.stringify({mode:'static_source_contracts_only',behavioral_acceptance:false,opened_database:false,executed_business_transactions:false,checks,passed},null,2));
process.exitCode=passed?0:1;

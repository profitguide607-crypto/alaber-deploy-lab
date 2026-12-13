import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const read=p=>readFileSync(new URL(`../${p}`,import.meta.url),'utf8');
const compact=s=>s.replace(/\s+/g,'');
const has=(s,...patterns)=>patterns.forEach(p=>assert.ok(compact(s).includes(compact(p)),p));
const checkout=read('server/src/commerce/checkout-order.ts');
const service=read('server/src/commerce/commerce.service.ts');
const migration=read('server/src/migrations/064_delivery_checkout_contract.ts');
const categories=read('server/src/shipping/delivery-categories.service.ts');
const routes=read('server/src/shipping/delivery-categories.controller.ts');
const sales=read('server/src/accounting/sales.service.ts');
const invoice=read('server/src/accounting/delivery-invoice.ts');
const math=read('server/src/accounting/invoice-bases.ts');
const tax=read('server/src/accounting/tax-policy.service.ts');
const repository=read('app/lib/features/shipping/delivery_categories_repository.dart');
const root=read('app/lib/features/cart/commerce_repository.dart');
const remote=read('app/lib/features/cart/commerce_checkout_remote.dart');
const quote=read('app/lib/features/cart/commerce_checkout_quote.dart');
const ui=read('app/lib/features/cart/cart_checkout_review.dart');
const panel=read('app/lib/features/cart/cart_checkout_panel.dart');
const transport=read('app/lib/core/sync/commerce_sync_transport.dart');
const checks=[];
const check=(name,fn)=>{try{fn();checks.push({name,passed:true});}catch(e){checks.push({name,passed:false,error:e.message});}};
check('Only new migration registered after 063; no catalog data generated',()=>{
 const db=read('server/src/database.service.ts');
 has(db,"{ id: '064_delivery_checkout_contract', sql: deliveryCheckoutContractMigration }");
 assert.ok(db.indexOf("id: '064_delivery_checkout_contract'")>db.indexOf("id: '063_account_contact_aliases'"));
 assert.ok(!/INSERT\s+INTO\s+(products|product_variants|accounts|orders|sales_invoices)/i.test(migration));
});
check('Server shipping model extends existing methods, not another mutable price catalog',()=>{
 has(migration,'ALTER TABLE x7_delivery_methods ADD COLUMN currency','ALTER TABLE x7_delivery_methods ADD COLUMN service_variant_id','ALTER TABLE x7_delivery_methods ADD COLUMN revenue_account_id','ADD COLUMN revision');
 assert.ok(!/CREATE TABLE.*(delivery_categories|delivery_prices)/i.test(migration));
});
check('Delivery snapshot binds company order item service revenue account currency and reviewed quote',()=>has(migration,'CREATE TABLE order_delivery_snapshots','quote_hash TEXT NOT NULL','oi.quantity=1 AND oi.line_total_minor=NEW.fee_minor',"v.item_kind='service'","a.account_type='revenue'",'o.company_id=NEW.company_id','o.currency=NEW.currency'));
check('Approved delivery snapshots and source item cannot be changed/deleted',()=>has(migration,'order_delivery_snapshot_immutable_update','order_delivery_snapshot_immutable_delete','delivery_order_item_immutable_update','delivery_order_item_immutable_delete'));
check('Invoice tax evidence cannot change after issue',()=>has(migration,'invoice_tax_detail_insert_draft','invoice_tax_detail_update_draft','invoice_tax_detail_delete_draft',"<>'draft'"));
check('Return SQL validator uses net caps and remaining quantity, historical rows untouched',()=>{
 has(migration,'DROP TRIGGER sales_return_line_validate','NEW.quantity<=l.quantity-','NEW.amount_minor<=l.net_line_total_minor-', 'i.tax_price_mode IS NOT NULL');
 assert.ok(!/UPDATE\s+(sales_invoices|sales_return_lines|sales_returns)\s+SET/i.test(migration));
});
check('Category route uses authenticated actor and typed input with key',()=>has(routes,'@UseGuards(AccessTokenGuard)',"@Controller('companies/:companyId/delivery-categories')","@Put(':id')",'SaveDeliveryCategoryDto',"@Headers('idempotency-key')",'req.userId'));
check('Category options permit only existing active service variants and company revenue ledgers',()=>has(categories,"v.item_kind='service'","p.status='active'","account_type='revenue' AND is_posting=1 AND is_active=1",'Select an existing active service variant; no synthetic product is created'));
check('Management read/write and shopper read permissions remain separate',()=>has(categories,"admin?'companies:manage':'catalog:read'","this.accounting.assertCompanyPermission(actor,company,'companies:manage')"));
check('Category write validates revision currency minor unit integer and ID',()=>has(categories,'Number.isSafeInteger(input.feeMinor)','Number.isSafeInteger(input.expectedRevision)','input.expectedRevision<0','Active registered currency required','old?.revision??0','input.expectedRevision'));
check('Category replay precedes revision check and reuses exact hashed content',()=>{
 has(read('server/src/commerce/command-decision.ts'),'const result=accountingTransaction(db,()=>');has(read('server/src/accounting/accounting-utils.ts'),"database.exec('BEGIN IMMEDIATE')");
 const save=categories.slice(categories.indexOf('  save('),categories.indexOf('  approved('));
 assert.ok(save.indexOf('if(prior)')<save.indexOf('old?.revision??0'));
 has(save,"const scope=`delivery-category:${company}:${actor}`",'prior.request_hash!==hash','JSON.stringify(normalized)','recordedCommand(this.db','this.accounting.audit','INSERT INTO idempotency_records');
});
check('Shopper category listing excludes internal mapping and unusable links',()=>has(categories,"${admin?'service_variant_id,revenue_account_id,':''}","AND active=1 AND EXISTS(SELECT 1 FROM product_variants",'a.company_id=x7_delivery_methods.company_id'));
check('Checkout preview and commit use one authoritative price planner',()=>has(checkout,'private prices(', 'this.prices(userId,companyId,warehouseId,company.functional_currency,couponCode,delivery)', 'const tax=new TaxPolicyService', 'const bases=invoiceBases('));
check('Preview is read transaction only, no customer creation stock or ledger write',()=>{
 const preview=checkout.slice(checkout.indexOf('  quote('),checkout.indexOf('  checkout('));
 has(preview,"this.db.exec('BEGIN')",'this.canShopCompany','publicQuote','quoteHash:plan.quoteHash');
 assert.ok(!/ensureCompanyCustomer|INSERT INTO|UPDATE \w+ SET|issueOrderInvoice|commitForOrder/.test(preview));
});
check('Public quote hides internal offers tax accounts and revenue mapping',()=>has(checkout,'offers:internalOffers,taxes:internalTaxes,delivery:selected,...publicQuote','publicDelivery=selected?{id:selected.id,revision:selected.revision,label:selected.label,feeMinor:selected.feeMinor}:null'));
check('Quote hash binds server cart prices category revision accounts tax date and totals',()=>has(checkout,'cartRevision:cartRevision(this.db,userId)','serviceVariantId:selected.service_variant_id','revenueAccountId:selected.revenue_account_id','taxRevision:tax.revision,date','taxes:tax.lines',"createHash('sha256').update(JSON.stringify(quote))"));
check('Quote rejects category revision currency or duplicate shipping service in cart',()=>has(categories,'row.currency!==currency','row.revision!==selected.revision',"row.revision!==selected.revision)throw new ConflictException"));
check('Shipping service cannot be bought as merchandise and appended twice',()=>has(checkout,'lines.some(l=>l.variant_id===selected.service_variant_id)','Delivery service must not also occur in the merchandise cart'));
check('Legacy confirmed order fingerprints and replay kept before new delivery gate',()=>{
 const part=checkout.slice(checkout.indexOf('  checkout('));
 has(part,'const legacyHash=createHash','expectedCartRevision?createHash',':legacyHash;','delivery?createHash','JSON.stringify({requestHash,delivery,reviewedQuoteHash})');
 assert.ok(part.indexOf('if(previous)')<part.indexOf('legacy unresolved checkout requires review'));
 assert.ok(part.indexOf('if(previous)')<part.indexOf('cartRevision(this.db,userId)!==expectedCartRevision'));
});
check('New unresolved legacy checkout cannot omit shipping quote or generate new key',()=>has(checkout,"if(!delivery||!reviewedQuoteHash)throw new ConflictException('Delivery quote required; legacy unresolved checkout requires review')",'if(!!delivery!==!!reviewedQuoteHash)'));
check('Commit re-evaluates exact quote hash under immediate transaction',()=>has(checkout,"this.db.exec('BEGIN IMMEDIATE')",'reviewedQuoteHash!==plan.quoteHash','Checkout quote changed; explicit review required'));
check('Client reviewed cart is validated against actual stored cart without reconstruction',()=>{
 has(checkout,'assertReviewedCart({reviewedPrice,reviewedItems,lines,currency,subtotalMinor:subtotal');
 assert.ok(!checkout.includes('for (const item of reviewedItems) this.setCartItem'));
});
check('Order delivery service and immutable snapshot are saved in order transaction before invoice',()=>{
 has(checkout,'if(selected){',"VALUES(?,?,?,?,?,1,?,?)",'INSERT INTO order_delivery_snapshots','reviewedQuoteHash!');
 assert.ok(checkout.indexOf('INSERT INTO order_delivery_snapshots')<checkout.indexOf('this.sales.issueOrderInvoice'));
});
check('Delivery fee added once to subtotal and pre-tax total, not again after invoice',()=>has(checkout,'currency,subtotal+fee,evaluation.discountMinor,evaluation.totalMinor+fee','invoice.totalMinor!==plan.tax.grossMinor','invoice.subtotalMinor!==plan.tax.netMinor','invoice.taxMinor!==plan.tax.taxMinor'));
check('Order exposed and FX quote totals use issued invoice gross',()=>has(checkout,"UPDATE orders SET total_minor=? WHERE id=?",'run(invoice.totalMinor,orderId)','targetCurrency,invoice.totalMinor'));
check('Checkout invoice uses same snapshotted tax date as reviewed plan',()=>{has(checkout,"this.sales.issueOrderInvoice(orderId,userId,'store_order','credit',plan.quote.date)");has(sales,"taxDate??new Date().toISOString().slice(0,10)");});
check('Invoice allocation excludes shipping from merchandise discount',()=>has(math,'const fee=shipping[0]?.line_total_minor??0','const goods=lines.filter(l=>l!==shipping[0])','discounted=BigInt(total)-BigInt(fee)','if(shipping.length)bases.set(shipping[0].id,fee)'));
check('Cumulative BigInt merchandise allocation conserves totals and zero-price lines',()=>has(math,'cumulativeBase+=BigInt(line.line_total_minor)','cumulativeAllocated=cumulativeBase*discounted/goodsBase','allocated=cumulativeAllocated-allocatedBefore','discounted>goodsBase'));
check('Tax arithmetic is exact integer half-up and rejects unsafe/negative inputs',()=>{
 has(tax,'items.some(i=>!Number.isSafeInteger(i.baseMinor)||i.baseMinor<0)','this.roundedTax(item.baseMinor,rate,10000+rate)','this.roundedTax(item.baseMinor,rate,10000)','product=BigInt(base)*BigInt(rate)','(product*2n+den)/(2n*den)','Inclusive tax rules exceed the base');
 assert.ok(!tax.includes('Math.round(item.baseMinor*rate'));
});
check('Immediate revenue splits actual service net into configured shipping ledger',()=>has(sales,'invoiceRevenueLines(this.db,this.accounting,order.company_id,orderId,invoiceId,tax.netMinor,costCenterId)'));
check('Deferred receipt recognition reuses same frozen revenue split',()=>has(read('server/src/accounting/receipt-accounting.ts'),'invoiceRevenueLines(db,accounting,policy.company_id,orderId,invoice.id,invoice.net_subtotal_minor,cc)'));
check('Revenue allocation reads immutable snapshot not current category price',()=>{
 has(invoice,'invoiceDelivery(db,orderId)','rows.length!==1',"rows[0].item_kind!=='service'",'delivery.revenue_account_id','goodsNet=netTotal-deliveryNet');
 assert.ok(!invoice.includes('FROM x7_delivery_methods'));
});
check('Merchandise commission basis excludes shipping service and its fee',()=>has(read('server/src/marketplace/marketplace-commission.service.ts'),'order.subtotal_minor-=delivery.fee_minor','order.total_minor=order.subtotal_minor-order.discount_minor','variant_id<>?'));
check('Returns use issued NET snapshot and tax details not source raw unit price',()=>{
 const returns=sales.slice(sales.indexOf('  returnInvoice('));
 has(returns,'returnedShare(source.net_line_total_minor,returned.quantity,line.quantity,source.quantity)','returnedShare(t.tax_amount_minor,returned.quantity,line.quantity,source.quantity)','Historical returns differ from cumulative issued net');
 assert.ok(!returns.includes('line.quantity*source.unit_price_minor')&&!returns.includes('Math.round(t.tax_amount_minor*line.quantity'));
});
check('Returns reject missing legacy snapshots tax mismatch quantity and gross excess',()=>has(sales,'Legacy invoice return requires financial snapshot review','this.accounting.assertWarehouseCostCenterAccess(actorId,companyId,invoice.warehouse_id)','taxRows.reduce((n,t)=>n+t.tax_amount_minor,0)!==source.tax_total_minor','priorReturns.amount+amount>invoice.total_minor'));
check('Shipping return debits frozen revenue ledger, not merchandise sales returns',()=>has(sales,'if(netAmount-shippingNet>0)','if(shippingNet>0)journalLines.push({accountId:delivery!.revenue_account_id','creditMinor:customerCredit'));
check('Return is credit/receivable accounting, not a fabricated payment payout',()=>{const returns=sales.slice(sales.indexOf('  returnInvoice('));assert.ok(!returns.includes('INSERT INTO payment_receipts'));has(returns,"this.accounting.accountId(companyId,'customer_credits')",'idempotency_key,request_hash');});
check('Shopper receipt projection hides internal shipping account mapping',()=>{
 const projection=invoice.slice(invoice.indexOf('export function publicInvoiceDelivery'));
 has(projection,'quote_hash:row.quote_hash','fee_minor:row.fee_minor');
 assert.ok(!projection.includes('revenue_account_id:')&&!projection.includes('service_variant_id:'));
 has(service,'delivery:publicInvoiceDelivery(this.db,orderId)');
});
check('Delivery snapshot database gate binds live approved method at creation',()=>has(migration,'d.revision=NEW.method_revision','d.fee_minor=NEW.fee_minor','d.revenue_account_id=NEW.revenue_account_id','delivery snapshot must match currently approved method'));
check('Print exposes frozen merchandise discount instead of an unexplained line-total gap',()=>has(read('server/src/accounting/print.service.ts'),'مجموع أسعار البنود قبل الخصم','الخصم المعتمد'));
check('Existing invoice and thermal print consume service line without adding another fee',()=>has(read('server/src/accounting/print.service.ts'),'التوصيل، إن اختير، مدرج كبند خدمة مرة واحدة','فئة التوصيل'));
check('Local shipping path remains source of local-company prices, not cloud fallback',()=>has(repository,'if (local(company))','DeliveryCategories.list(','No fallback to device-managed prices','server_shipping_requires_connection'));
check('Cloud shipping repository keeps actor DB company and permission fences',()=>has(repository,'runRepositoryWork(','SessionUser.fromJson(row)','selectedCompanyProvider','admin ? \'companies:manage\' : \'catalog:read\''));
check('Administrative intent is persisted atomically before HTTP, unknown result retained',()=>{
 has(repository,'store.database.transaction(()','pending(company).isNotEmpty',"type: 'delivery_category_intent'","'status': 'awaiting_ack'",'await _send(store, intent)');
 assert.ok(repository.indexOf("'status': 'awaiting_ack'")<repository.indexOf('await _send(store, intent)'));
 assert.ok(!/deleteEntity|\.remove\(|\.delete\(/.test(repository));
});
check('Administrative retries preserve key payload actor destination and expected revision',()=>has(repository,"headers: {'Idempotency-Key': intent['id']}","intent['api_destination'] != requireValidApiBaseUrl",'input[\'expectedRevision\'] + 1','shipping_context_changed','shipping_network_quarantined'));
check('Cloud management extends existing screen with real service/account selectors',()=>has(read('app/lib/features/shipping/delivery_categories_screen.dart'),"part 'delivery_categories_cloud.dart';",'_cloudBody(company)','await _editCloud(company, category)'));
check('Cloud management preserves draft context after await and exposes pending same-key retry',()=>has(read('app/lib/features/shipping/delivery_categories_cloud.dart'),'repo.retry(company','identical(actor,ref.read(sessionProvider).asData?.value)','خدمة توصيل موجودة في الكتالوج','حساب إيراد التوصيل التحليلي'));
check('Quote service rechecks actor company warehouse revision category and money shape',()=>has(quote,'_cartWork(','_requireSettledCommerce(local, actor)',"result['actorId'] != actor","result['cartRevision'] != revision","delivery['revision'] != category.revision","result['netMinor'] + result['taxMinor'] != result['totalMinor']"));
check('Quote HTTP endpoint cannot forward credentials via redirects',()=>has(quote,"'/checkout/quote'",'followRedirects: false','maxRedirects: 0'));
check('Root deep-copies review and actually forwards it before first guarded await',()=>{
 const block=root.slice(root.indexOf('  Future<Map<String, dynamic>> checkout({'),root.indexOf('  String newIdempotencyKey()'));
 has(block,'final reviewedQuote = reviewedCloudQuote == null','jsonDecode(jsonEncode(reviewedCloudQuote))','reviewedCloudQuote: reviewedQuote');
 assert.ok(block.indexOf('final reviewedQuote')<block.indexOf('return _cartWork('));
});
check('Checkout origin getter reads only normalized metadata without direct HTTP writes',()=>has(read('app/lib/features/cart/commerce_repository_helpers.dart'),'String get _commerceApiDestination','requireValidApiBaseUrl(_ref.read(dioProvider).options.baseUrl)'));
check('New client intents cannot enqueue without approved quote, old pending unchanged',()=>{
 has(remote,"if (reviewedCloudQuote == null)","throw StateError('server_delivery_quote_required')");
 assert.ok(remote.indexOf('if (existing != null)')<remote.indexOf('server_delivery_quote_required'));
 has(remote,"wire['reviewedQuoteHash'] != reviewedCloudQuote?['quoteHash']","'reviewedQuoteHash': reviewedCloudQuote['quoteHash']","'apiDestination': _commerceApiDestination");
});
check('Checkout UI explicitly shows goods discount shipping net tax gross before send',()=>has(ui,'_reviewCloudQuote(',"quote['subtotalMinor']","quote['discountMinor']","quote['netMinor']","quote['taxMinor']","quote['totalMinor']",'اعتماد هذا المبلغ وإرسال الطلب','إلغاء دون إرسال'));
check('Checkout review expires on actor DB company warehouse category coupon address payment change',()=>has(ui,'identical(actor,ref.read(sessionProvider).asData?.value)','identical(db,ref.read(localDatabaseProvider).asData?.value)','_tierId == selected.id','_addressId == addressId','_method == payment','_coupon.text.trim() == coupon'));
check('Cart page uses approved category provider and labels preliminary total honestly',()=>has(panel,'approvedDeliveryCategoriesProvider','الإجمالي المعروض مبدئي قبل خصم/ضريبة الخادم','quote == null'));
check('Checkout send rejects changed destination and acknowledges exact gross and frozen fee revision/hash',()=>has(transport,'checkout_destination_changed_review_required',"c['apiDestination'] != normalizeApiBaseUrl(dio.options.baseUrl)","result['total_minor'] != totals['totalMinor']", "d['quote_hash'] != wire['reviewedQuoteHash']", "d['fee_minor'] != (c['reviewedTotals'] as Map?)?['feeMinor']"));
const passed=checks.every(c=>c.passed);
console.log(JSON.stringify({mode:'static_source_contracts_only',opened_database:false,migrations_executed:false,business_transactions_executed:false,behavioral_acceptance:false,checks,passed},null,2));
process.exitCode=passed?0:1;

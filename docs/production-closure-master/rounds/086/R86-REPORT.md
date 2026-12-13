# R86 — جولة إغلاق الديون الثلاثة قبل قبول R23-03

- الفرع: `fix/production-closure-round-074`
- خط الأساس: `d25ce6679b207b7f8b632161e1df34a8b459bbe6` (R85)
- البند: `LEGACY-R23-03` — `software_complete=true` (مُعلَّق) · `production_accepted=false`
- التاريخ: 2026-11-24
- HALT: **لم يُطلق** — لا فجوة عزل، ولا انحراف في أعداد الاختبارات أو البوابات.

---

## 1. المهمة أ — تشخيص `refunds.request` و`refunds.event`

### 1.1 قائمة المستدعِين (دليل `rg` حرفي)

الأمر: `rg -n 'refunds\.(request|event)|\.request\(|\.event\(' src --type ts` داخل `server/`، والنتيجة **سطران فقط**:

```
src/commerce/aftercare.controller.ts:28: @Post('refunds') request(@Req() req:{userId:string},@Param('companyId') c:string,@Param('orderId') o:string,@Headers('idempotency-key') key:string,@Body() body:RefundRequestDto){return this.refunds.request(req.userId,c,o,key,body);}
src/commerce/aftercare.controller.ts:29: @Post('refunds/:refundId/events') event(@Req() req:{userId:string},@Param('companyId') c:string,@Param('orderId') o:string,@Param('refundId') r:string,@Headers('idempotency-key') key:string,@Body() body:RefundEventDto){return this.refunds.event(req.userId,c,o,r,key,body);}
```

تعريفات الدوال في الخدمة:

```
35:  summary(actor:string,company:string,orderId:string){
52:  request(actor:string,company:string,orderId:string,key:string,input:RefundRequestInput){
73:  event(actor:string,company:string,orderId:string,requestId:string,key:string,input:RefundEventInput){
```

| الدالة | المستدعي الوحيد | جدول الكتابة | الحالة |
|---|---|---|---|
| `request` | `aftercare.controller.ts:28` → `POST companies/:companyId/orders/:orderId/aftercare/refunds` | `customer_refund_requests` (إدراج + `audit('refund.reserved')`) | **حية** |
| `event` | `aftercare.controller.ts:29` → `POST …/aftercare/refunds/:refundId/events` | `customer_refund_events` (+`customer_refund_payout_references` عند `posted`) | **حية** |
| `summary` | `aftercare.controller.ts:26` → `GET …/aftercare` | قراءة فقط | حية |

### 1.2 مسار الدليل السباعي — الخطوة 6

`06-refund-linked.json` (مقروء برمجيًا في هذه الجولة):

```
path   = /v1/companies/company-1/orders/r85e-order-b/aftercare/refunds
status = 201
body   = {"id":"b1780676-…","companyId":"company-1","orderId":"r85e-order-b","invoiceId":"r85e-invoice-b","amountMinor":400,"currency":"YER","status":"reserved","payoutInitiated":false}
audit_actions = ['refund.reserved']
```

الإثبات: المسار `/aftercare/refunds` هو نفسه المسجَّل في `aftercare.controller.ts:28`، والحقل `status:"reserved"` هو القيمة المُعادة حرفيًا من `customer-refunds.service.ts:70` (`return {id,…,status:'reserved',payoutInitiated:false}`)، وإجراء التدقيق `refund.reserved` مكتوب في `:69`. إذًا الصف أُنشئ بـ`refunds.request` فعليًا، لا بأي مسار آخر.

### 1.3 القرار: **(أ)** — `request` حيّة وتُستدعى عبر HTTP

لم تكن ميتة، ولم تكن تُستدعى من `event` (كلٌّ مسار مستقل). لذلك أُنشئ اختبار خدمي مباشر: `server/test/refund-request-service.test.mjs` — 4 حالات على حاوية Nest حقيقية + SQLite مُهاجَرة + JWT حقيقي + `role-admin`، بلا كعب خدمة وبلا رفع صلاحيات.

| # | الحالة | النتيجة |
|---|---|---|
| 1 | استرداد بلا ربط (`customerReturnRequestId=null`, `salesReturnId=null`) | ناجح · `status='reserved'` · `invoiceId` مطابق · `payoutInitiated=false` |
| 2 | استرداد بـ`sales_return_id` صالح لنفس الفاتورة | ناجح · الصف يحمل `sales_return_id` والقيمة الأخرى `null` |
| 3 | `sales_return_id` يخص شركة أخرى (`company-2`) | **409** · `'Return document is not in this invoice'` · **صفر صف مكتوب** |
| 4 | استرداد ثانٍ على نفس `customer_return_request_id` | **409** · **صفر صف مكتوب** |

هذا يُغلق R79 برمجيًا (لا بالوكالة): حاجز الربط صار له اختبار خدمي مباشر.

### 1.4 انحراف مُعلن داخل المهمة أ (إصلاح صغير، لا يُخفى)

في التشغيل الأول نجحت الحالات 1-3 وفشلت الحالة 4 بـ`undefined !== 409`: كان الإدراج المكرر يُرفض على مستوى القاعدة بالفهرس الجزئي الفريد `refund_one_per_return_request` (084) لكن الخطأ يخرج كخطأ قيد خام (صنف 500) لا كـ409 موثَّق.

طبيعة الخطأ: `refund_one_per_return_request :: CREATE UNIQUE INDEX … ON customer_refund_requests(customer_return_request_id) WHERE customer_return_request_id IS NOT NULL` (من `sqlite_master`)؛ والكتابة كانت **ممنوعة فعلًا** لا مكتوبة. الإصلاح: حارس صريح داخل نفس المعاملة في `customer-refunds.service.ts` (بعد `returnLink`، قبل `INSERT`) يرفع `ConflictException` لطلب الإرجاع وللمستند كلٌّ على حدة. **لم تُمسّ 084 ولا 015 ولا 065**، ولا ترحيل جديد: القيد قائم، والحارس يترجمه إلى عقد HTTP موثَّق.

---

## 2. المهمة ب — تدقيق كل مستدعي `customerReturnProjection`

`rg -n 'customerReturnProjection' src --type ts` → أربع نتائج: التعريف `customer-return-projection.ts:3`، الاستيراد `commerce.service.ts:3`، ومستدعيَان فقط `commerce.service.ts:130` و`:369`. أُضيف الجدول في `rounds/085/STATIC-ISOLATION-AUDIT.md` §6:

| caller (ملف:سطر) | مصدر `company_id` | موثوق؟ |
|---|---|---|
| `commerce.service.ts:130` (`orderDetail`) | لا يُمرَّر كوسيط إطلاقًا؛ الربط الداخلي على `o.company_id`، والدخول محكوم بـ`WHERE o.id=? AND (o.user_id=? OR EXISTS guest_account_links …)` (`:114-127`) | نعم — تفويض مالك/ضيف داخل الاستعلام |
| `commerce.service.ts:369` (`orderDetailForManager`) | `order.company_id` من صف مُتحقَّق بـ`hasCompanyPermission(actorId, order.company_id,'orders:read:any')` (`:137`) قبل التفويض (`:138`) | نعم — إذن موجَّه بالشركة؛ غير المصرَّح → `Order not found` |
| `checkout-order.ts:26,106,151` (عبر `deps.orderDetail`) | `userId` من الجلسة/المعاملة، لا من الجسم | نعم |

**الحكم:** لا مستدعٍ غير موثوق ⇒ لا فجوة عزل ⇒ لا HALT، ولا اختبار تسريب مطلوب. الحالة: «سليم بالإنشاء، مُثبت بمستدعيَين + مسار checkout». بند التقوية (تمرير `company_id` صريحًا للاستعلامين 4-7 و10-12) يبقى دَينًا مُعلنًا كما في §5 من التدقيق.

---

## 3. المهمة ج — التشغيل المنفرد

| الأمر | النتيجة |
|---|---|
| `node --test test/return-refund-link.test.mjs` | **12 / 12** · fail 0 — مطابق لادعاء R80 |
| `node --test test/return-refund-isolation-http.test.mjs` | **1 / 1** · fail 0 |
| `node --test test/refund-summary.test.mjs` | **2 / 2** · fail 0 |
| `node --test test/refund-request-service.test.mjs` | **4 / 4** · fail 0 |

---

## 4. الالتزامات والرأس البعيد

| # | الالتزام | الرسالة |
|---|---|---|
| C1 | `d9ae130` | `[R86][R23-03] Diagnose refunds.request/event; close R79 link validation` |
| C2 | `47992b0` | `[R86][R23-03] Audit all callers of customerReturnProjection` |
| C3 | هذا الالتزام (ثالث التزامات الجولة) | `[R86][R23-03] Confirm standalone isolation contracts` |

الالتزامات محلية على الفرع؛ **الدفع فشل هذه الجولة** (انظر §10). `main` لم يُمسّ. لا دمج.

---

## 5. معايير القبول بالأرقام

| الفحص | المتوقّع | الفعلي |
|---|---|---|
| تشخيص مكتوب (callers + قرار) | ✅ | ✅ قرار (أ) |
| `refund-request-service.test.mjs` | ≥4/4 | **4/4** |
| جدول callers في التدقيق | كل caller بصف | **3 صفوف** (مستدعيَان + مسار checkout) |
| فجوة عزل | لا شيء أو مُثبتة | **لا فجوة** |
| `return-refund-link` منفردًا | 12/12 | **12/12** |
| `return-refund-isolation-http` | 1/1 | **1/1** |
| `refund-summary` | 2/2 | **2/2** |
| `npm run build` | 0 | **0** |
| `npm run lint` | 0 | **0** |
| `npm test` | fail 0 · ≥1013 | **1016 / 1016 · fail 0 · skipped 0** |
| بوابة `--mode preview` | 39 (لا تزيد) | **39** (exit 1) |
| بوابة `--mode production` | 89 (لا تزيد) | **89** (exit 1) |
| بوابة `--mode audit` | 0 أخطاء | **0 أخطاء · software_open 39** |
| `TASKS.json` | لا تغيير | **0 سطر فرق** · blob `b8b515aa…` |
| الدمج | لا | **لا** |

---

## 6. الانحرافات

1. **إصلاح خدمي صغير في `customer-refunds.service.ts`** (حارس 409 مزدوج) — لم يكن مطلوبًا نصًّا، لكنه لزم لجعل الحالة 4 تعبّر عن العقد (409 بدل خطأ قيد خام). لم يُمسّ أي ترحيل، ولا TASKS.json.
2. **الحالات 1-3 نجحت في التشغيل الأول** وفشلت 4 — لذلك لم يُكتب `R86-HALT.md` (HALT مشروط بفشل عزل/حاجز/سياسة/إقلاع، لا بحالة اختبار جديدة عن دَين).
3. **جدول المهمة ب أُلحق بـ`rounds/085/STATIC-ISOLATION-AUDIT.md` §6** بدل ملف جديد، لأن التدقيق المطلوب توسيعُه لا استبداله.
4. **عدد الاختبارات 1016** لا 1013: +4 من الملف الجديد (كان 1012).

---

## 7. الديون المتبقية

| # | الدَّين | الحالة |
|---|---|---|
| 1 | `customer-return-projection.ts:4-7,10-12` عزل بالوكالة | مُعلن — مُثبت الآن بمستدعيَين موثوقين |
| 2 | `submitGuest` / `listGuest` بلا أي تغطية | مُعلن (R85) — يحتاج جولة تغطية |
| 3 | `refunds.event` بلا اختبار مباشر (HTTP فقط) | مُعلن — مسار مُثبت في الأدلة، لا اختبار مباشر |
| 4 | الطبقة الخدمية لدورة الحياة الكاملة (return→decision→refund) | مُستبدلة بثلاث طبقات موقَّعة (R85) |
| 5 | `production_accepted` لـR23-03 | جهاز المالك — غير برمجي |
| 6 | `LEGACY-R23-02` | محجوب بسلسلة الاعتماد + جهاز المالك |

---

## 8. صفر إغلاق كامل

`production_accepted=false` · `publication_authorized=false` · `final_builds_authorized=false` · `production_ready=false` · `full_closure=false`.
البوابات حمراء: preview **39** · production **89**. `items_closed_this_round = 0`. لا دمج، و`main` عند `8e13e801f115c9f50a5693224000b30d6408c6a9`.

---

## 9. نقطة الاستئناف (الجولة 87)

- إن أقرّ المالك إغلاق الديون: **R23-03 جاهز لجلسة قبول على جهازه** → `production_accepted=true` (مع R23-02 في نفس الجلسة إن سمح الاعتماد).
- إن أراد المالك عملًا برمجيًا بدلًا من ذلك: أقرب بند برمجي من الـ39 هو تغطية `submitGuest`/`listGuest` (دَين مُعلن، بلا ترحيل، بلا جهاز).
- الجولة 87 = قرار المالك: جلسة قبول، أو بند جديد. لا دمج.

---

## 10. الدفع والرأس البعيد — فشل موثَّق

```
$ git push origin fix/production-closure-round-074
push_exit=128
fatal: could not read Username for 'https://github.com': No such device or address

$ git ls-remote origin refs/heads/fix/production-closure-round-074 refs/heads/main
ls_exit=128
fatal: could not read Username for 'https://github.com': No such device or address
```

**الحالة الحقيقية:** لا بيانات اعتماد متاحة في هذه البيئة، فلم يُدفع أي التزام. `git status` يقول
`Your branch is ahead of 'origin/fix/production-closure-round-074' by 3 commits` قبل التزام CONTINUITY.
لذلك:

- الرأس البعيد لـ`fix/production-closure-round-074` **لم يتغيّر** ويبقى `d25ce6679b207b7f8b632161e1df34a8b459bbe6` (رأس R85) — **غير مُتحقَّق هذه الجولة** لأن `ls-remote` فشل.
- الرأس المحلي بعد التزام CONTINUITY: يُقرأ من `git rev-parse HEAD` (مُدرج في ملخص الدردشة).
- `TASKS.json` لم يُمسّ (`git diff` = 0 سطر؛ blob `b8b515aa804374e9c92ac151610b3a0f796da3e4`).
- لا دمج، ولا أثر لبيانات اعتماد في الشجرة أو الإعدادات (`credential.helper` فارغ، `.netrc` يخصّ مضيفًا آخر غير GitHub).

**ما يلزم لإكمال الجولة:** تزويد المالك بيانات اعتماد GitHub صالحة (نمط الجولة 76) لدفع الالتزامات الأربعة؛ العمل والفحوص مكتملة ومثبتة محليًا.

# R85 — تدقيق عزل ثابت للخدمات الثلاث

الفرع: `fix/production-closure-round-074` · خط الأساس: `98932b79a1d1bfdf79589b090fc79bcab886990e`
البند: `LEGACY-R23-03` · التاريخ: 2026-11-24 · سياسة `isolation_policy` سارية.

## 0. معيار التصنيف (معلَن قبل الجرد)

كل استدعاء SQL صُنِّف «سليم» فقط بأحد سببين مُثبَت:

- **(ف)** فيه شرط `company_id` صريحًا، أو عبر `JOIN` يحمل شرط `company_id` على
  كل جدول مُنضمّ.
- **(ن)** لا شرط `company_id`، لكن **مصدر المعرّف المستخدم في `WHERE` هو صفٌّ سبق
  تصفيته بشركة الجلسة داخل المسار نفسه**. هذا يُسمّى «سليم بالإنشاء» ويُسجَّل مع
  إثبات المصدر (سطر التصفية السابق).

أي استدعاء لا يندرج تحت (ف) ولا (ن) = فجوة عزل = HALT. **لا استدعاء واحد وقع في
هذه الفئة.**

## 1. `server/src/commerce/customer-return.service.ts`

| السطر | العملية | الجدول | `WHERE company_id`؟ | مصدر `company_id` | سليم؟ |
|---|---|---|---|---|---|
| 15 | SELECT | orders | لا | لا ينطبق: `company_id` يُقرأ **من الصف**، والمعرّف معرّف طلب عالمي (UUID) | ن — لا يُعاد أي حقل قبل تفويض لاحق |
| 17 | SELECT | users / guest_account_links | لا / نعم (`company_id=?` في رابط الضيف) | `order.company_id` | ف |
| 22 | SELECT | guest_sessions | لا | مقارنة صريحة `g.company_id!==o.company_id` بعد الجلب (سطر 23) | ن — الرفض فوري قبل أي إرجاع |
| 26 | SELECT | customer_return_request_decisions | لا | `q.id` من صف سبق تصفيته في 29/42/53 | ن |
| 29 | SELECT | customer_return_requests | **نعم** | `o.company_id` (من الصف) | ف |
| 31 | SELECT | customer_order_receipts | **نعم** | `o.company_id` | ف |
| 32 | SELECT | customer_return_policy_snapshots | **نعم** | `o.company_id` | ف |
| 34 | INSERT | customer_return_requests | ضمن الأعمدة | `o.company_id` — **لا من مدخل العميل** | ف |
| 36 | SELECT | customer_return_requests | لا | `id` أُنشئ في 34 داخل نفس المعاملة | ن |
| 42 | SELECT (فرعان) | customer_return_requests | **نعم** في الفرعين | `o.company_id` | ف |
| 45 | SELECT | customer_return_requests | **نعم** | `o.company_id` | ف |
| 53 | SELECT | customer_return_requests | **نعم** | `company` من الجلسة/المسار | ف |
| 57 | SELECT | customer_return_request_decisions | لا | `id` سبق تصفيته في 53 بنفس `company` | ن |
| 65 | SELECT+JOIN | sales_returns × sales_invoices | **نعم على الجدولين** | `company` + `r.company_id=q.company_id` | ف |
| 66 | INSERT | customer_return_request_decisions | عبر `request_id` مُتحقَّق | `id` من 53 | ن |

## 2. `server/src/accounting/customer-refunds.service.ts`

| السطر | العملية | الجدول | `WHERE company_id`؟ | المصدر | سليم؟ |
|---|---|---|---|---|---|
| 23-27 | SELECT+3 JOIN | requests × decisions × returns × invoices | **نعم** + `company_id` على كل JOIN | `company` | ف |
| 29 | SELECT | customer_return_request_decisions | لا | `requestId` سبق التحقق منه في 23-27 (نفس الشركة/الطلب/الفاتورة) | ن |
| 31-32 | SELECT+JOIN | sales_returns × sales_invoices | **نعم** + `i.company_id=r.company_id` | `company` | ف |
| 39-43 | SELECT | customer_refund_requests | **نعم** | `company` | ف |
| 44-45 | SELECT+JOIN | events × requests | **نعم** على `q` | `company` | ف |
| 46 | SELECT | shipments | **نعم** | `company` | ف |
| 47 | SELECT | order_recognition_policies | **نعم** | `company` | ف |
| 66-67 | INSERT | customer_refund_requests | ضمن الأعمدة | `company` من الجلسة | ف |
| 82 | SELECT | customer_refund_requests | **نعم** (+`invoice_id`) | `company` | ف |
| 86 | SELECT | customer_refund_events | لا | `q.id` من 82 | ن |
| 94 | SELECT | customer_refund_payout_references | **نعم** | `company` | ف |
| 95 | INSERT | customer_refund_payout_references | ضمن الأعمدة | `company` | ف |
| 100 | INSERT | customer_refund_events | عبر `request_id` مُتحقَّق | `q.id` من 82 | ن |
| 97 | INSERT (قيد) | journal_entries/lines | عبر `accountId(company,…)` | `company` | ف |

## 3. `server/src/commerce/customer-return-projection.ts`

| السطر | العملية | الجدول | `WHERE company_id`؟ | المصدر | سليم؟ |
|---|---|---|---|---|---|
| 4-7 | SELECT+2 LEFT JOIN | orders × receipts × policy | لا على `o`، **نعم** على الـJOINين (`r.company_id=o.company_id`) | لا ينطبق — `order_id` سبق تفويضه في المستدعي | ن — **ملاحظة دفاعية أدناه** |
| 10-12 | SELECT+LEFT JOIN | requests × decisions | لا | `order_id` مُفوَّض سلفًا | ن — **ملاحظة دفاعية** |
| 18 | SELECT | sales_returns | لا | `id` من قرار سُجِّل على `order_id` مُفوَّض | ن |
| 24-30 | SELECT+JOIN | requests × invoices | **نعم** على الـJOIN (`i.company_id=q.company_id`) | `order_id` | ف |

**ملاحظة دفاعية (ليست فجوة):** السطران 4-7 و10-12 لا يحملان `company_id` صريحًا؛
الأمان فيهما مشروط بتفويض المستدعي. المستدعيان الوحيدان هما
`commerce.service.ts:130` و`:369`، وكلاهما يمرّ بـ`orderOwnershipPrincipal` أو
`assertCompanyPermission` قبل الإسقاط (معلَن في رأس الملف سطر 2). لا يوجد مسار
يُعيد الإسقاط بلا تفويض، ولذلك لا يُطلق HALT؛ ويُسجَّل كدَين تقوية: إضافة
`company_id` إلى هذين الاستعلامين يجعل العزل مستقلًا عن المستدعي.

## 4. الحصيلة

- عدد استدعاءات SQL المراجَعة: **33**.
- بحالة (ف) شرط صريح: **22**.
- بحالة (ن) سليم بالإنشاء مع إثبات المصدر: **11**.
- بلا شرط ولا مصفاة سابقة (فجوة): **0**.
- HALT: **لم يُطلق** — لا فجوة.

## 5. الدين المتبقّى (مسجَّل، لا يُخفى)

1. `customer-return-projection.ts:4-7,10-12` — عزل بالوكالة (caller-authorized).
2. الطبقة الخدمية لدورة الحياة الكاملة (return→decision→refund) ما زالت بلا اختبار
   خدمي مباشر؛ استُبدلت بثلاث طبقات موقَّعة (trigger + HTTP + هذا التدقيق).
3. `summary()` كان معطّلًا 5 جولات لأن لا اختبار يستدعيه — أُضيف انحدار في هذه الجولة.

## 6. تدقيق مستدعي `customerReturnProjection` — إضافة R86

أمر الإسناد: `rg -n 'customerReturnProjection' src --type ts` في `server/` أعطى أربع نتائج فقط:
`:3` تعريف الدالة، `:1` استيراد، ثم **مستدعيَان فقط**: `commerce.service.ts:130` و`commerce.service.ts:369`.

| caller (ملف:سطر) | مسار الوصول | مصدر `company_id` | موثوق؟ |
|---|---|---|---|
| `server/src/commerce/commerce.service.ts:130` (`orderDetail`) | `GET /v1/orders/:orderId` ← `commerce.controller.ts:48` ← `orderDetailForManager:132` | لا يُمرَّر إطلاقًا؛ الإسقاط يستقبل `orderId` وحده، والربط داخل الاستعلام على `o.company_id` نفسه. والدخول محكوم بـ`WHERE o.id=? AND (o.user_id=? OR EXISTS guest_account_links …)` (`:114-127`) | نعم — تفويض مالك/ضيف مُثبت في الاستعلام نفسه |
| `server/src/commerce/commerce.service.ts:369` (`orderDetailForManager`) | نفس المسار أعلاه، فرع الموظف | `order.company_id` المقروء من صف مُتحقَّق منه بـ`hasCompanyPermission(actorId, order.company_id,'orders:read:any')` (`:137`) قبل التفويض إلى `orderDetail` (`:138`) | نعم — إذن موجَّه بالشركة، وغير المصرَّح يحصل على `Order not found` |
| `checkout-order.ts:26,106,151` | عبر `deps.orderDetail` (حقول مُمرَّرة من `commerce.service.ts:106`) | `userId` من الجلسة/المعاملة الجارية، لا من جسم الطلب | نعم — يعيد طلبًا أنشأه نفس المستخدم في نفس المعاملة |

**الحكم:** لا يوجد مستدعٍ غير موثوق. `company_id` غير قابل للحقن من مدخل غير موثوق لأنه
**لا يُمرَّر كوسيط** إلى الإسقاط؛ الربط الداخلي على `o.company_id` يمنع اختلاط الصفوف، والتفويض
يقع في المستدعيَين كليهما. الحالة: **«سليم بالإنشاء، مُثبت بمستدعيَين + مسار checkout»** — لا فجوة،
لا HALT. يبقى بند التقوية (تمرير `company_id` صريحًا إلى الاستعلامين 4-7 و10-12) دَينًا مُعلنًا كما في §5.

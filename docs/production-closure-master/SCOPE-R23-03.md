# SCOPE-R23-03 — نطاق بند «عقد طلب إرجاع موحد وربط المراجعة بمستند المرتجع»

- البند: `LEGACY-R23-03` — الأولوية P0 — الحالة في `TASKS.json`: `RECONCILE_REMAINING_SCOPE` — `software_complete: false`.
- الجولة: 77 — المرحلة أ (استكشاف وتوثيق فقط، بلا كود منتج).
- خط الأساس: `4f3d12645ff95f0f9096c1c785b94bafc12439e4` (الفرع `fix/production-closure-round-074`، شجرة عمل نظيفة).
- القاعدة المرجعية: `boundary_conflict_rule` في `CONTINUITY.json` (أُقرّت في الجولة 76، تُطبَّق استباقيًا).

---

## 1. نصّ البند الحرفي من `TASKS.json`

```json
{
  "id": "LEGACY-R23-03",
  "title": "إكمال عقد طلب إرجاع موحد للخادم وربط المراجعة بمستند المرتجع القائم",
  "priority": "P0",
  "phase": 3,
  "status": "RECONCILE_REMAINING_SCOPE",
  "dependencies": ["LEGACY-R23-02", "LEGACY-R23-04"],
  "source_links": ["../R23-execution/SOURCE-GATE.json", "../R23-execution/evidence-source/"],
  "verified_subscopes": [],
  "remaining_acceptance": "ملكية الطلب وعزل الشركة وإعادة المحاولة؛ قبول/رفض موثق من الإدارة وربط الفحص والاسترداد دون تكرار",
  "software_complete": false,
  "production_accepted": false,
  "legacy_status_preserved": "SOURCE_VERIFIED_ACCEPTANCE_OPEN",
  "do_not_reopen_verified_subscopes": true,
  "blocking_for_production": true
}
```

**الترجمة التشغيلية (تفكيك النصّ إلى بنود قابلة للإغلاق):**

| # | بند القبول الفرعي | الحالة الفعلية |
|---|---|---|
| A | عقد طلب إرجاع موحد للخادم | منفّذ في المصدر |
| B | ربط المراجعة بمستند المرتجع القائم | منفّذ جزئيًا (اتجاه واحد) |
| C | ملكية الطلب (ownership) | منفّذ في المصدر |
| D | عزل الشركة (tenant isolation) | منفّذ في المصدر |
| E | إعادة المحاولة (retry) | منفّذ جزئيًا (CAS بلا مفتاح idempotency) |
| F | قبول/رفض موثق من الإدارة | منفّذ في المصدر (سجل + تدقيق) |
| G | **ربط الفحص والاسترداد دون تكرار** | **غير منفّذ — فجوة هيكلية** |

---

## 2. سطح العمل الحالي (ملفات وأسطر)

### 2.1 «المرتجع» — المصطلح مشترك بين أربعة كيانات مختلفة الطبيعة

| المصطلح | الكيان | الموضع | الطبيعة |
|---|---|---|---|
| المرتجع المالي (مبيعات) | `sales_returns` | `server/src/migrations/015_inventory_period_returns.ts:24-40` | مستند محاسبي ثابت (immutable) مرتبط بفاتورة |
| سطور المرتجع | `sales_return_lines` | `015_inventory_period_returns.ts:42-50` | سطور مرتبطة بسطور الفاتورة وحصرًا |
| طلب الإرجاع (العميل) | `customer_return_requests` | `server/src/migrations/075_customer_return_intake.ts:8-18` | طلب عميل (intake) قابل للمراجعة |
| قرارات المراجعة | `customer_return_request_decisions` | `075_customer_return_intake.ts:20-27` | سلسلة قرارات بمراجعات (revisions) |
| لقطة سياسة الإرجاع | `customer_return_policy_snapshots` | `075_customer_return_intake.ts:2-7` | لقطة 24 ساعة لكل طلب (`CHECK(hours=24)`) |
| طلب الاسترداد النقدي | `customer_refund_requests` | `server/src/migrations/065_aftercare_settlement.ts:22-29` | كيان مستقل مرتبط بـ`invoice_id` فقط |
| أحداث الاسترداد | `customer_refund_events` | `065_aftercare_settlement.ts:30-37` | `uncertain`/`posted`/`not_sent` |
| مراجع الصرف | `customer_refund_payout_references` | `065_aftercare_settlement.ts:40-44` | إثبات الصرف |
| مرتجعات المشتريات (مورّد) | `purchase_returns` | `server/src/migrations/027_purchase_returns.ts:2` | نطاق آخر تمامًا (جهة المورّد) |

**الخلاصة:** كلمة «return» تحمل معنيين مختلفين مشروعين — طلب عميل (075) ومستند محاسبي (015) — ونصّ البند ذاته يفترض التمييز («ربط المراجعة بمستند المرتجع **القائم**»). إذًا لا يوجد تناقض تعريف.

### 2.2 عقد الإرجاع على الخادم (البند A)

`server/src/commerce/customer-return.controller.ts:15-19`:

| السطر | المسار | المصادقة |
|---|---|---|
| 15 | `POST orders/:orderId/return-requests` | `AccessTokenGuard` |
| 16 | `GET orders/:orderId/return-requests` | `AccessTokenGuard` |
| 17 | `POST guest/orders/:orderId/return-requests` | ترويسة `x-guest-session` |
| 18 | `GET guest/orders/:orderId/return-requests` | ترويسة `x-guest-session` |
| 19 | `POST companies/:companyId/return-requests/:id/review` | `AccessTokenGuard` |

DTO موحّد: `ReturnDto` (`reason` 3..500) و`ReviewDto` (`state` ⊂ {reviewing,rejected,fulfilled}، `note`، `expectedRevision`، `salesReturnId?`) — `customer-return.controller.ts:5-11`. خدمة واحدة لكلا المسارين (`CustomerReturnService`) — `customer-return.service.ts:12`. التسجيل في الوحدة: `commerce.module.ts:19`.

### 2.3 الملكية وإعادة المحاولة (C، E)

`server/src/commerce/customer-return.service.ts`:

| السطر | المنطق |
|---|---|
| 16-20 | `user()`: الملكية عبر `orderOwnershipPrincipal` — غير المالك يحصل على `NotFoundException` |
| 21-25 | `guest()`: مطابقة `guest_session_id` + `company_id` + `warehouse_id` من جلسة ضيف نشطة غير مرتبطة |
| 27-37 | `submit()`: المعاملة + إعادة التحقق `authorize()` داخل المعاملة (السطر 28) |
| 29-30 | تكرار الإرسال: نفس `principal` + نفس النصّ ⇒ يعيد السجل القائم؛ نصّ مختلف ⇒ `ConflictException` |
| 31 | شرط الإيصال: `status='delivered'` + وجود `customer_order_receipts` |
| 32-33 | نافذة الإرجاع من اللقطة |
| 50-57 | `review()` في `accountingTransaction` مع CAS عبر `expectedRevision` |
| 52 | إعادة إرسال مطابقة (نفس state/note/الوثيقة) ⇒ يُعيد القرار القائم دون كتابة |
| 53 | `prior.state ∈ {fulfilled,rejected}` أو `revision` غير مطابق ⇒ `ConflictException` |

القيد البنيوي: `UNIQUE(company_id,order_id,principal_key)` — `075_customer_return_intake.ts:17`: **طلب واحد لكل طلب شراء لكل جهة** (لا يسمح بطلبات إرجاع متعددة/متتابعة لنفس الطلب).

### 2.4 عزل الشركة (D)

| الموضع | الحماية |
|---|---|
| `075_customer_return_intake.ts:29-34` | `return_intake_order_scope`: يرفض الطلب إذا لم يتطابق المالك + الإيصال + الشركة |
| `customer-return.service.ts:41` | `listUser`: غير المالك يحتاج `orders:read:any` + `screen:order-management` |
| `customer-return.service.ts:42,45` | كل الاستعلامات مقيّدة بـ`company_id` + `order_id` (+`principal_key`) |
| `customer-return.service.ts:47` | المراجعة تتطلب `orders:write` + `orders:read:any` + `screen:order-management` |
| `customer-return.service.ts:51` | `WHERE id=? AND company_id=?` — لا مراجعة عابرة للشركات |

### 2.5 «مستند المرتجع القائم» وكيفية إنشائه

- المُنشئ الوحيد: `SalesService.returnInvoice` — `server/src/accounting/sales.service.ts:286`.
  - صلاحية `accounting:write` (`:287`).
  - مفتاح idempotency إلزامي 16..128 حرفًا (`:289-290`) + `request_hash` (`:294`) + استرجاع سابق (`:296-303`).
  - يرفض تجاوز الكمية المرتجعة (`:321-322`)، ويطابق الضريبة (`:326-327`)، ويحسب الرصيد الدائن (`:346`).
  - يُنشئ قيدًا محاسبيًا (`:363-365`) وكتابة `sales_returns` (`:367`) وسطورها (`:370`) وحركة مخزون (`:375`) وتدقيق `sales.return_posted` (`:378`).
- المسار: `POST :companyId/invoices/:invoiceId/returns` — `server/src/accounting/accounting.controller.ts:162-165`.
- حراس القاعدة: `sales_return_validate` (فاتورة صادرة + قيد مرحّل) — `015:56-60`؛ `sales_return_line_validate` (سطر فاتورة + سعر مطابق) — `015:65-69`؛ عدم التعديل/الحذف — `015:61-64` و`70-71`.
- الحركة المخزنية `sales_return` مسموحة الإشارة سالبًا فقط — `015:33-36`.

### 2.6 ربط المراجعة بالمستند (B) — ما هو موجود فعلًا

| الطبقة | الحماية | الموضع |
|---|---|---|
| المخطط | عمود `sales_return_id` في القرار + `CHECK` يلزمه عند `fulfilled` فقط | `075_customer_return_intake.ts:24` و`:26` |
| القاعدة | `return_decision_document_scope`: المستند يجب أن ينتمي لفاتورة نفس الطلب ونفس الشركة | `075:35-39` |
| الخدمة | تحقق مسبق مطابق قبل الكتابة | `customer-return.service.ts:49` و`:54` |
| الثبات | `return_decision_no_update` / `_no_delete` | `075:42-43` |
| التدقيق | `customer.return.reviewed` مع `state` و`revision` | `customer-return.service.ts:56` |

**اتجاه الربط أحادي:** القرار يشير إلى المستند؛ ولا يوجد أي عمود في `sales_returns` (أو `sales_return_lines`) يشير إلى `customer_return_requests`، والمستند ثابت بقاعدة (`015:61-62`) فلا يمكن ربطه بأثر رجعي دون ترحيل جديد.

### 2.7 طبقة الاسترداد (G) — منفصلة تمامًا

- `customer_refund_requests` مرتبط بـ`company_id/invoice_id/customer_id/asset_account_id` فقط — `065:22-29`. **لا عمود لـ`customer_return_request_id` ولا لـ`sales_return_id`.**
- سياسة المراجع الثاني: `customer-refunds.service.ts:68` — `Independent second authorized reviewer required`.
- منع الصرف المكرر ماليًا: `refund_one_terminal_event` (`065:38`) و`refund_journal_once` (`065:39`) و`refund_request_credit_validate` (`065:62-68`).
- العرض التجميعي: `invoice_aftercare_balances` (`065:51-60`) — يجمع `sales_returns.customer_credit_minor` في `credit_created_minor` ويخصم `refunded_minor` و`reserved_minor`.
- الحراسة المتقاطعة: `return_aftercare_guard` (`065:78`) يمنع بدء مرتجع على فاتورة مغلقة أو ذات استرداد غير محسوم.

### 2.8 الواجهة والعميل

- `app/lib/features/orders/customer_return_policy.dart` — لقطة السياسة (`customer-intake-v1`، 24 ساعة).
- `app/lib/features/orders/customer_return_review.dart` — يعرض `state` و`decision_note` (من نتيجة بحث؛ لم يُقرأ الملف كاملًا بعد).
- `app/lib/features/orders/order_tracking_screen.dart` و`orders_screen.dart` — لوحة الطلب (`staffView: canManageOrders`).
- `app/lib/features/accounting/sales_aftercare_posting.dart` — `requestReturn` محلي.
- **غير متحقق:** هل تُعرض `sales_return_id` في واجهة المراجعة؟ وهل يُزامَن طلب الإرجاع المحلي مع الخادم؟ (يسجّل كسؤال لا كافتراض).

### 2.9 الاختبارات القائمة

`server/test/r23-return-contract.test.mjs` — 49 سطرًا، 5 اختبارات:

| السطر | ما يثبته |
|---|---|
| 9 | نافذة 24 ساعة دقيقة، وسياسة افتراضية `manual_policy_review` |
| 19 | 8 حراس `return_%` تُنشأ دون أي صف تجاري |
| 29 | الموظف لا يؤكد استلام العميل بامتلاك `orders:write` |
| 36 | لا تسريب طلب حساب آخر ولا قبول ترويسة ضيف غير موثقة |
| 45 | مراجعة بلا صلاحية لا تُنشئ قرارًا ولا مستند استرداد |

---

## 3. الفجوة المحدّدة

### F1 — «ربط الفحص والاسترداد دون تكرار» غير موجود بنيويًا (P0، الفجوة الجذرية)

لا يوجد أي مسار بيانات يربط قرار إرجاع (`customer_return_request_decisions.id`) أو مستند مرتجع (`sales_returns.id`) بطلب استرداد (`customer_refund_requests.id`). الأدلة: الأعمدة في `065:22-29` لا تحوي أي مرجع للمرتجع؛ ولا يوجد استعلام في `customer-refunds.service.ts` يقرأ `sales_returns` أو `customer_return_requests` (نتيجة قراءة الملف: 87 سطرًا، مواضع الاستعلام 26، 28، 47، 63، 74-78 — كلها على جداول الاسترداد والفاتورة).

نتائج هذه الفجوة:
1. يمكن إنشاء استرداد لفاتورة **بلا أي طلب إرجاع**، والعكس: قرار `fulfilled` بلا استرداد يُتابع أبدًا.
2. لا يمكن إثباتًا من البيانات أن مرتجعًا محددًا رُدّ مبلغه مرة واحدة؛ المنع الحالي مالي تجميعي على مستوى الفاتورة (`065:62-68`) لا على مستوى المرتجع.
3. لا يوجد حاجز يمنع «مرتجعان لنفس الفاتورة ⇒ محاولة استرداد مضاعفة» إلا بمقدار سقف الرصيد الدائن.

### F2 — الربط الحالي (B) أحادي الاتجاه ولا يتحقق من مطابقة المحتوى

`customer-return.service.ts:54` و`075:35-39` يتحققان فقط من أن المستند ينتمي لفاتورة **نفس الطلب ونفس الشركة**؛ لا يتحققان من أن قيمة المستند أو سطوره تطابق سبب الطلب، ولا أن المستند أُنشئ بعد الطلب (قد يكون مرتجعًا سابقًا لنفس الفاتورة). المراجعة بصلاحية `orders:write` (`:47`) أعلى من إنشاء المستند الذي يتطلب `accounting:write` (`sales.service.ts:287`) — فصل واجبات سليم، لكنه يسمح بإعلان `fulfilled` على مستند أنشأه غير المُعلن بلا أثر يربط بينهما.

### F3 — إعادة المحاولة (E): لا مفتاح idempotency للمراجعة

`review()` يعتمد على `expectedRevision` (CAS) وعلى مساواة تامة بين (state, note, salesReturnId) لإعادة القرار القائم (`:52`). إعادة إرسال بعد استجابة مفقودة ونصّ ملاحظة مختلف ⇒ `409` لا إعادة آمنة. لا عمود مفتاح للمراجعة في `075:20-27`.

### F4 — قيد طلب واحد لكل طلب شراء

`UNIQUE(company_id,order_id,principal_key)` (`075:17`) يمنع طلبات إرجاع متعددة/جزئية متتابعة لنفس الطلب. محدودية موثّقة لا خلل — لكنها تعني أن «دون تكرار» لا يمكن تحقيقه على مستوى العناصر إلا بمعرّف طلب.

### F5 — الإبلاغ للعميل عند القرار

لا حدث ولا إشعار خارج `audit_log` (`customer-return.service.ts:56`). النصّ لا يطلبه صراحةً؛ يُسجَّل كسؤال نطاق.

---

## 4. خطة التنفيذ المقترحة (المرحلة ب — تحتاج إذنك)

### الخطوة 1 — ترحيل 076 مضاف (Additive only)

- ملف جديد: `server/src/migrations/076_return_refund_link.ts`
- إضافة عمودين قابلين للعدم إلى `customer_refund_requests`: `customer_return_request_id TEXT REFERENCES customer_return_requests(id) ON DELETE RESTRICT` و`sales_return_id TEXT REFERENCES sales_returns(id) ON DELETE RESTRICT` — **لا تعديل على 015 ولا 065** (كلاهما مطبّق وثابت).
- فهرس فريد جزئي: `CREATE UNIQUE INDEX refund_one_per_return ON customer_refund_requests(sales_return_id) WHERE sales_return_id IS NOT NULL;`
- حاجز: `CREATE TRIGGER refund_return_link_validate ...` يرفض الاسترداد المرتبط إن لم يكن للطلب قرار `fulfilled` بنفس `sales_return_id` ونفس الشركة.
- اختبار: `server/test/return-refund-link.test.mjs` — إنشاء الجداول التابعة، إثبات (أ) الاسترداد غير المرتبط يبقى مسموحًا كما اليوم (توافق خلفي)، (ب) ربط مرتجع باسترداد ثانٍ يُرفض، (ج) ربط قرار `reviewing` يُرفض، (د) شركة أخرى تُرفض.

### الخطوة 2 — دعم العمودين في خدمة الاسترداد

- `server/src/accounting/customer-refunds.service.ts` (87 سطرًا، متسع للنمو): قبول `salesReturnId?` في `request()`، والتحقق داخل المعاملة قبل الإدراج (السطر 47).
- الاختبار: توسيع `return-refund-link.test.mjs` بحالة إيجابية (مرتجع fulfilled ⇒ استرداد مرتبط واحد) وحالة سلبية (محاولة ثانية ⇒ `ConflictException` بلا كتابة).

### الخطوة 3 — قراءة موحّدة (عقد إرجاع موحد للقراءة)

- توسيع `current()` في `customer-return.service.ts:26` بحقول مضافة فقط: `sales_return_number`, `refund_state` (`none`/`requested`/`posted`/`not_sent`) عبر `LEFT JOIN` على العمودين الجديدين.
- **لا حذف ولا تغيير معنى حقل قائم** — إضافة صرفة متوافقة مع `customer_return_review.dart`.
- الاختبار: تأكيد وجود المفاتيح الجديدة وعدم اختفاء `state`/`decision_note`/`revision`.

### الخطوة 4 — idempotency للمراجعة (اختياري، يحتاج قرارك)

- إمّا عمود `idempotency_key` في ترحيل 076 (مع فهرس فريد جزئي)، أو الاكتفاء بالـCAS وتوثيق سلوك `409` كعقد صريح.
- الاختبار (إن نُفِّذ العمود): إعادة إرسال بنفس المفتاح ونصّ مختلف ⇒ تُعيد القرار الأصلي دون كتابة.

### الخطوة 5 — إغلاق البند

- لا يُرقّى `LEGACY-R23-03` في `TASKS.json` إلا بعد: خطوات 1-3 منفّذة، اختباراتها ناجحة هذا الدور، حزمة الخادم كاملة خضراء، وبوابات `audit/preview/production` بلا زيادة في الأخطاء. البوابات الحالية: `audit` ناجحة، `preview` 40، `production` 90 — ولن تُخضرّ ببند واحد؛ لذا الإغلاق البرمجي للبند لا يعني جاهزية الإنتاج.

---

## 5. المخاطر على العقود القائمة

| العقد | الخطر | المنع |
|---|---|---|
| `invoice_aftercare_balances` (`065:51-60`) | تغيير دلالة `credit_created_minor`/`reserved_minor` | لا تعديل على العرض؛ العمودان الجديدان لا يدخلان الحساب |
| `refund_request_credit_validate` (`065:62-68`) | إضافة عمود تكسر شرط `CHECK` أو التريجر | الترحيل 076 مضاف فقط، والتريجر الجديد منفصل |
| `sales_returns` ثابت (`015:61-64`) | محاولة ربط عكسي عبر `UPDATE` | الربط يُخزَّن في جدول الاسترداد فقط (اتجاه واحد معاكس) |
| `r23-return-contract.test.mjs:24` (عدد حراس `return_%` = 8) | ترحيل 076 يضيف تريجرات بأسماء `return_` | تسمية التريجر الجديد `refund_return_link_*` دون بادئة `return_` |
| واجهة `customer_return_review.dart` (`row['state']`, `row['decision_note']`) | كسر العرض بحذف مفاتيح | إضافة صرفة فقط |
| مسار `POST :companyId/invoices/:invoiceId/returns` (`accounting.controller.ts:162`) | إلزام `salesReturnId` على كل استرداد يكسر عملاء قائمين | العمودان اختياريان؛ الإلزام فقط عند تمرير `salesReturnId` |
| حدّ 499 سطرًا للمصدر | نمو الخدمات | `customer-return.service.ts` 59 سطرًا، `customer-refunds.service.ts` 87 سطرًا |
| سقف `preview/production` | رفع أخطاء البوابات | لا تغيير في `TASKS.json` قبل خضرة الاختبارات |

---

## 6. ما لا يدخل النطاق (صراحةً)

1. أي تعديل على الواجهة (Flutter) — لا شاشات ولا ودجات ولا ترجمات.
2. أي تغيير في شكل مستند قائم: `sales_returns`، `sales_return_lines`، `customer_refund_requests` القائمة، أو عرض `invoice_aftercare_balances`.
3. أي ترحيل بيانات (backfill) أو إعادة كتابة صفوف تاريخية.
4. تغيير نافذة الـ24 ساعة أو لقطة السياسة (`075:5`).
5. فتح `LEGACY-R23-02` (المفتوح) أو إعادة فتح نطاقات مثبتة (`do_not_reopen_verified_subscopes: true`).
6. إشعارات/بريد/واتساب عند القرار (F5) — بند منفصل إن أردته.
7. رفع `LEGACY-SMART-ID-P3` و`LEGACY-R23-10`: مانعهما البوابات لا كود الاستيراد.
8. أي دمج في `main` أو تغيير في بوابات القبول.

---

## 7. قرارات مطلوبة من مالك النطاق

- **D1:** هل يُصرّح بترحيل جديد `076` (مضاف فقط)؟ بدونه لا يمكن إغلاق F1 — الربط يحتاج عمودًا، و`015`/`065` مطبّقان وثابتان.
- **D2:** هل يبقى الاسترداد **مسموحًا بلا طلب إرجاع** (توافق خلفي للاستردادات غير المرتبطة بمرتجع) أم يصبح إلزاميًا؟
- **D3:** هل يُضاف `idempotency_key` للمراجعة (الخطوة 4) أم يُوثَّق سلوك `409` كعقد؟
- **D4:** هل قيد «طلب واحد لكل طلب شراء» (`075:17`) مقبول كسلوك نهائي، أم تريد طلبات جزئية متتابعة (يستلزم ترحيلًا أوسع)؟

---

## 8. حالة الإغلاق

**صفر إغلاق.** لم يُرقَّ أي بند في `TASKS.json`، ولم يُكتب سطر منتج، ولم يُنشأ اختبار قابل للتنفيذ في هذه المرحلة.

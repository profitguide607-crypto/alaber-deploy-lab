# R84 — فحص شامل لقيود المخطط قبل التشغيل الأول (fixture_policy)

الفرع: `fix/production-closure-round-074` · خط الأساس: `b6333a5f577ddebc0abf53e175eb503b96f845a3`
البند: `LEGACY-R23-03` · التاريخ: 2026-11-24 · `TASKS.json` لم يُمسّ في هذه الخطوة.

## 0. المنهج

لم يُقرأ المخطط من مهاجرة الإنشاء فقط. الجرد أُخذ من `sqlite_master` على قاعدة مُهاجَرة
بالكامل (84 ترحيلًا) عبر `DatabaseService(':memory:')`، أي أن **الأثر التراكمي لكل ALTER
وإعادة بناء جدول وtrigger وفهرس جزئي** داخل في الجرد. عدد الجداول المفحوصة: 20،
وعدد الـtriggers المفحوصة نصًّا: 24.

## 1. جرد القيود لكل جدول يُدخل فيه الـfixture

| الجدول | القيد | قيمته في الـfixture (قبل) | صحيح؟ | الإصلاح |
|---|---|---|---|---|
| `users` | `email` UNIQUE NOT NULL، `password_hash`/`display_name` NOT NULL، `status` CHECK(pending,active,suspended,closed) | يملأ الخمسة، `active` | نعم | — |
| `companies` | `functional_currency` CHECK `GLOB '[A-Z][A-Z][A-Z]'` أو NULL | `UPDATE ... 'YER'` | نعم | — |
| `warehouses` | FK `(company_id,inventory_account_id)→accounts(company_id,id)`، UNIQUE`(company_id,code)`، فهرس جزئي فريد `idx_warehouse_default ON (company_id) WHERE is_default=1` | `inventory_account_id=company:1300` موجود، `is_default=0` | نعم | — |
| `customers` | UNIQUE`(company_id,user_id)`، `customer_type` CHECK، `CHECK(customer_type<>'guest' → user_id NOT NULL)`، FK `(company_id,receivable_account_id)` | يُدرج صفًّا جديدًا لكل مالك | **لا** | trigger `user_company_access_creates_customer_account` (AFTER INSERT على `user_company_access`) يُنشئ صفّ عميل تلقائيًا لنفس `user_id`، فيصطدم UNIQUE في الاختبار الثاني (المالك يمنح نفسه `role-customer`). الإصلاح: يُعاد استخدام الصف القائم (`SELECT id FROM customers WHERE company_id=? AND user_id=?`) ولا يُدرج ثانٍ |
| `orders` | `source_type` CHECK `IN ('store_order','manual_admin')` | `'manual'` | **لا** (سبب HALT R83) | `'manual_admin'` |
| `orders` | `invoice_draft_validate`: يجب أن يطابق الطلب شركة/مخزن/**عميل**/نوع مصدر الفاتورة | `customer_id` غير مذكور ⇒ NULL | **لا** | يُمرَّر `customer_id` = معرّف العميل الفعلي |
| `orders` | `idempotency_key` NOT NULL، UNIQUE`(user_id,idempotency_key)`، `currency` length=3، `subtotal/total >= 0` | يملأها | نعم | — |
| `journal_entries` | `journal_entry_insert_draft`: **الإدراج يجب أن يكون `draft`** | يُدرج `status='posted'` | **لا** (حاجز غير مكتشَف سابقًا) | يُدرج `draft` ثم `UPDATE ... status='posted'` |
| `journal_entries` | `journal_post_validate`: عملة الشركة مضبوطة ومطابقة، ≥2 سطر، متوازن بمجموع موجب، حسابات `is_active=1 AND is_posting=1`، لا فترة مقفلة | لا أسطر أصلًا | **لا** | سطران: مدين `company:1100` (نقد، posting) 1000، دائن `company:4100` (مبيعات، posting) 1000 |
| `journal_entries` | UNIQUE`(company_id,entry_number)` | `JE-<suffix>` | نعم | — |
| `journal_lines` | `journal_lines_insert_draft`: السطر يتطلب رأسًا `draft` ومطابقة `company_id` | لا أسطر | **لا** | تُدرج قبل الترحيل |
| `journal_lines` | `CHECK((debit>0 AND credit=0) OR (credit>0 AND debit=0))` | — | — | يلتزم به الإصلاح |
| `sales_invoices` | `invoice_draft_validate` (شركة/مخزن/عميل/نوع مصدر) | يفشل بسبب `customer_id`/`source_type` | **لا** | يُصلح ضمن إصلاحَي `orders` |
| `sales_invoices` | `total_minor = subtotal_minor`، `paid_minor ≤ total_minor`، CHECK `tax_price_mode` | 1000/1000/1000 | نعم | — |
| `sales_invoices` | `invoice_issue_validate` يعمل على `UPDATE` فقط | الإدراج مباشرة بـ`issued` | مقبول (لا يُشغَّل) | لا تغيير — مقصود: الإدراج بحالة نهائية يتجاوز حاجز الإصدار، وهو سلوك الـfixture لا المنتج |
| `customer_order_receipts` | `mode` CHECK `IN ('paid','credit')` | `'paid'` | نعم | — |
| `customer_order_receipts` | PK `order_id` | صف واحد لكل طلب | نعم | — |
| `sales_returns` | `sales_return_validate`: فاتورة `issued/partially_paid/paid` + قيد `posted` بنفس الشركة والمخزن | قيد `posted` مباشرة ⇒ يفشل | **لا** | يزول بعد إصلاح القيد |
| `sales_returns` | UNIQUE`(company_id,return_number)`، UNIQUE`(company_id,idempotency_key)`، `customer_credit_minor ≤ amount_minor` | `SR-A`/`ret-a-0001`/300≤300 | نعم | — |
| `customer_return_requests` | `reason` CHECK 3..500، `manual_policy_review` IN(0,1)، UNIQUE`(company_id,order_id,principal_key)` | 3..500، 0 | نعم | — |
| `customer_return_requests` | `return_intake_order_scope`: طلب `delivered` + إيصال + `principal_key` مطابق للمالك | يطابق | نعم | — |
| `customer_return_request_decisions` | `state` CHECK، `note` 3..500، `CHECK(fulfilled ↔ sales_return_id NOT NULL)`، UNIQUE`(request_id,revision)` | يطابق | نعم | — |
| `customer_return_request_decisions` | `return_decision_document_scope`: المرتجع يجب أن يكون على فاتورة نفس الطلب | يطابق | نعم | — |
| `customer_refund_requests` | `refund_request_credit_validate`: `amount ≤ credit_created − refunded − reserved` من `invoice_aftercare_balances` + حساب أصل posting نشط | 100 ≤ 300، `company:1100` | نعم | — |
| `customer_refund_requests` | `refund_return_link_validate` + فهرسان جزئيان فريدان | مرتبط بقرار `fulfilled` مطابق | نعم | — |
| `customer_refund_requests` | `reason` trim 10..1000، FK `currency→currencies` | 46 حرفًا، `YER` مزروع | نعم | — |
| `accounts` | UNIQUE`(company_id,system_key)` | لا يُدرج حسابًا (يقرأ المزروع `company-N:1100`) | نعم | — |
| `user_company_access` / `user_company_roles` | PK مركّب، FK إلى `roles` | `role-admin`/`role-customer` مزروعة | نعم | — |

عدد القيود المكتشَفة: **26** قيدًا مؤثرًا على هذا الـfixture.
عدد المخالفات الحقيقية: **5** (سطر `source_type`، غياب `customer_id`، إدراج القيد `posted`
مباشرة، غياب سطور القيد، تصادم صف العميل التلقائي). أُصلحت الخمسة قبل التشغيل الأول.

## 2. عيب منتج حقيقي كشفه الفحص (P0، ليس عيب fixture)

`server/src/accounting/customer-refunds.service.ts:38-43` — استعلام `summary()` يحتوي
خطأً نحويًّا: قوس `COALESCE` غير مغلق، وفاصلة زائدة قبل `FROM`، وسطر `linked_return_id`
بلا فاصلة قبله. أُثبت بالتنفيذ المباشر:

```
SUMMARY SQL (as written in customer-refunds.service.ts:38-43) => ERROR: near ")": syntax error
CORRECTED SUMMARY SQL => PREPARED OK
```

`git log -L 38,43` ينسب الكتلة إلى الالتزام `bdfa6a3` — `[R79][R23-03] Link refund service to
return request and sales return`. الأثر: كل نداء `CustomerRefundsService.summary()`
يرمي خطأ SQLite، أي أن مسار «ملخّص الاسترداد» معطّل بالكامل في المنتج، ولم تكشفه أي
اختبارات لأن لا اختبار يغطّي `summary()` حتى الجولة 84. هذا العيب وحده يمنع اجتياز
حالات العزل 1 و3 (كلتاهما تستدعي `summary`).

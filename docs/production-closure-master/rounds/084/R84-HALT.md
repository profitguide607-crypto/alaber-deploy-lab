# R84 — HALT (fixture policy) · البند LEGACY-R23-03

الفرع: `fix/production-closure-round-074` · خط الأساس: `b6333a5f577ddebc0abf53e175eb503b96f845a3`
التاريخ: 2026-11-24 · `TASKS.json` لم يُمسّ · `software_complete` بقي `false`

## 1. سبب التوقّف

نُفِّذ التشغيل الوحيد المسموح: `node --test test/return-refund-isolation.test.mjs`.
النتيجة: **3 tests / 0 pass / 3 fail / 0 skip** — exit 1.

```
not ok 1 - isolation: a company-B employee cannot read, review or refund a company-A return
  error: 'FOREIGN KEY constraint failed'
  code: 'ERR_SQLITE_ERROR'
    scope (test/return-refund-isolation.test.mjs:53:6)
not ok 2 - isolation: a company-B ownership never resolves a company-A order…
  error: 'FOREIGN KEY constraint failed'   (نفس الموضع)
not ok 3 - isolation: a refund summary exposes only the requested company rows
  error: 'FOREIGN KEY constraint failed'   (نفس الموضع)
```

الموضع: السطر 53 = `INSERT INTO orders(...)`, التي تُدرج `sales_invoice_id = i` **قبل**
إدراج الفاتورة `i`. قيد `orders.sales_invoice_id REFERENCES sales_invoices(id)` يُرفض
لأن الصف المُشار إليه غير موجود بعد. هذا عيب **ترتيب إدراج** في الـfixture، لا عيب في
حارس العزل: لم يُنفَّذ أي استدعاء خدمة في الحالات الثلاث.

## 2. لماذا لم يُصلَح ولم يُعَد التشغيل

أمر الجولة 84 صريح: «فشل مرة = HALT = pivot دائم إلى HTTP. لا مزيد من إصلاح الـfixture.
لا تشغيل ثانيًا». الالتزام بذلك أرجح من إصلاح سادس في نفس الجولة، خصوصًا أن نمط
«فشل قيد واحد في كل تشغيل» هو ما أُوقف هذه الجولة لأجله.

ملاحظة أمانة: الفحص الشامل (FIXTURE-SCHEMA-AUDIT.md) أزال **خمس** مخالفات قبل التشغيل
(`source_type`، `customer_id` الغائب، إدراج القيد `posted` مباشرة، غياب سطور القيد،
تصادم صف العميل التلقائي) — أي أن الجرد نجح فيما وُضع له؛ القيد السادس (ترتيب FK)
قيد **متبادل** بين صفّين لا يظهر في جرد جدول واحد.

## 3. مخرَج الجولة الإيجابي: عيب منتج حقيقي أُصلح

`server/src/accounting/customer-refunds.service.ts:38-43` — `summary()` كان يحتوي خطأً
نحويًّا (قوس `COALESCE` غير مغلق، فاصلة زائدة قبل `FROM`، سطر `linked_return_id` بلا
فاصلة). أُثبت قبل الإصلاح:

```
SUMMARY SQL (as written) => ERROR: near ")": syntax error
CORRECTED SUMMARY SQL    => PREPARED OK
```

المنشأ: الالتزام `bdfa6a3` — `[R79][R23-03] Link refund service to return request and
sales return`. الأثر: كل نداء لملخّص الاسترداد كان يرمي خطأ SQLite في المنتج؛ لم يكشفه
اختبار لأن `summary()` لم يكن مغطّى. أُصلح، وهذا شرط لازم لاجتياز حالتَي العزل 1 و3
لاحقًا.

## 4. الطبقة HTTP — نجحت (إلزامية بغضّ النظر)

`server/test/return-refund-isolation-http.test.mjs`: تطبيق Nest حقيقي، JWT من
`/v1/auth/register`، أدوار حقيقية، بلا كعب خدمة.

```
ok 1 - isolation over HTTP: a company-B employee cannot read or review a company-A return request
# tests 1 / pass 1 / fail 0        exit 0
```

السلوك الفعلي اليوم: `GET /v1/orders/:orderId/return-requests` من شركة أخرى = **403**،
و`POST /v1/companies/:companyId/return-requests/:id/review` = **403**. لا صفّ قرار
مكتوب، ولا صفّ audit لشركة B عن الطلب، ومالك الطلب في شركته يقرأ 200 بصفّ واحد —
أي أن الرفض مُنطَّق لا انهيار عام.

## 5. ما لم يُنفَّذ

- المهمة هـ (`software_complete = true`, `evidence`, `verified_subscopes`): **لم تُنفَّذ** —
  مشروطة باجتياز أ–د.
- دورة الاسترداد السباعية (`rounds/084/evidence/`): **0 ملف** — لم تُولَّد، ولم يُختَلَق
  أي JSON يدويًا بدلًا منها.
- لا `R84-HALT` ⇒ لا؛ الـHALT مكتوب هنا وهو هذا الملف.

## 6. مسار الاستئناف (الجولة 85)

1. إصلاح ترتيب الإدراج فقط: `INSERT orders` بـ`sales_invoice_id NULL` ← `INSERT
   sales_invoices` ← `UPDATE orders SET sales_invoice_id` (مسموح: `closed_order_guard`
   يعمل على `status` فقط). تشغيل واحد.
2. أو إسقاط الطبقة الخدمية نهائيًا والاعتماد على HTTP وحده كدليل عزل — الطبقة HTTP
   مغطّاة وناجحة، والقرار قرار المالك.
3. بعد ذلك فقط: دورة الأدلة السباعية ثم `software_complete`.

لا دمج. `main` = `8e13e801f115c9f50a5693224000b30d6408c6a9`.

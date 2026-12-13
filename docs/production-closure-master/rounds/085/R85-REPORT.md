# R85 — تقرير الجولة (استبدال مُوقَّع + تدقيق عزل ثابت + software_complete)

الفرع: `fix/production-closure-round-074` · خط الأساس: `98932b79a1d1bfdf79589b090fc79bcab886990e`
البند: `LEGACY-R23-03` · التاريخ: 2026-11-24 · `production_accepted = false`

## 1. ملخص تنفيذي

`software_complete` انتقل إلى **true** لأول مرة في R23-03، والبوابتان انخفضتا
**40→39** و**90→89**. الاستبدال المُوقَّع نُفِّذ: حُذف اختبار الطبقة الخدمية، وحلّت
محله ثلاث طبقات مستقلة. `production_accepted` بقي `false` (جهاز المالك).

## 2. جدول الاستبدال (المهمة أ)

| البند | القيمة |
|---|---|
| المحذوف | `server/test/return-refund-isolation.test.mjs` |
| الجولة | 85 |
| توقيع المالك | `owner_signed: true` |
| السبب | دورة حياة خدمية تتطلب إدراجًا ثلاثي الأطوار لدورة FK + إصدار فاتورة + ترحيل قيد؛ تجاوزت ثلاث جولات HALT |
| البديل 1 | `return-refund-link.test.mjs` — 12/12 عزل على مستوى الـtrigger (R80) |
| البديل 2 | `return-refund-isolation-http.test.mjs` — 1/1 على سطح HTTP (R84) |
| البديل 3 | `STATIC-ISOLATION-AUDIT.md` — تدقيق مسار القراءة (R85) |
| الدين المتبقي | طبقة خدمية مؤجَّلة؛ تُعاد بناؤها إذا ظهر مسار قراءة/كتابة يتجاوز HTTP ويُظهر خطر عزل |

**ما حُذف:** ملف واحد (3 حالات) كان يفشل 3/3 بسبب ترتيب FK، لا بسبب العزل.
**بماذا استُبدل:** الطبقات الثلاث أعلاه، ولا حالة عزل واحدة فُقدت تغطيتها.
**الدين المتبقي:** لا اختبار خدمي مباشر لدورة (طلب ← قرار ← استرداد) متجاوزًا HTTP.

## 3. التدقيق الثابت (المهمة ب) — بلا فجوة

المستند: `rounds/085/STATIC-ISOLATION-AUDIT.md`

| المقياس | العدد |
|---|---|
| استدعاءات SQL مراجَعة | **33** |
| شرط `company_id` صريح (ف) | **22** |
| سليم بالإنشاء مع إثبات مصفاة سابقة (ن) | **11** |
| فجوة (بلا شرط وبلا مصفاة) | **0** |
| HALT | **لم يُطلق** |

دَين مسجَّل: `customer-return-projection.ts:4-7,10-12` يحمل عزلًا بالوكالة
(caller-authorized) — المستدعيان الوحيدان يفوّضان قبل الإسقاط، لكن الاستعلام نفسه
لا يحمل `company_id`.

## 4. انحدار summary() (المهمة ج) — مغلق

`server/test/refund-summary.test.mjs`: **2/2 pass**.

- الحالة 1 تثبت أن الاستعلام يُحضَّر ويُنفَّذ ويُعيد الشكل الموثَّق (كان يرمي
  `near ")": syntax error` قبل R84).
- الحالة 2 تثبت `status='reserved'` و`linked_return_id=null` والصرف المتاح، ورفض
  403 لمستخدم شركة أخرى على نفس المسار.

**جرد الدوال غير المُختبَرة (بلا إصلاح، جرد فقط).** القياس: بحث نصّي عن الاستدعاء
المباشر داخل `server/test/*.mjs`:

| الدالة | استدعاء مباشر في ملفات الاختبار | تغطية غير مباشرة |
|---|---|---|
| `CustomerRefundsService.summary` | **1** (جديد R85) | — |
| `CustomerRefundsService.request` | **0** | HTTP فقط عبر `scripts/r85-capture-evidence.mjs` (سكربت أدلة، ليس اختبارًا) |
| `CustomerRefundsService.event` | **0** | لا شيء |
| `CustomerReturnService.submitUser` / `listUser` / `review` | **0** | HTTP عبر `return-refund-isolation-http.test.mjs` (submit + list) |
| `CustomerReturnService.submitGuest` / `listGuest` | **0** | لا شيء |

أي أن **ستّ** دوال عامة بلا استدعاء مباشر في أي اختبار؛ منها `event` (مسار التسوية
المالية) و`submitGuest`/`listGuest` بلا أي تغطية إطلاقًا. يُسجَّل دَينًا معلنًا، لا إغلاق.

## 5. الأدلة السبعة (المهمة د)

`rounds/085/evidence/` — سبعة ملفات JSON من استجابات حقيقية (JWT حقيقي، أدوار
حقيقية، `company_id` من الجلسة، بلا كعب خدمة):

| # | الملف | الطلب | الحالة |
|---|---|---|---|
| 1 | `01-request-created.json` | `POST /v1/orders/:id/return-requests` (عميل) | 201 |
| 2 | `02-review-rejected.json` | `POST /v1/companies/company-1/return-requests/:id/review` (رفض) | 201 + `audit_log` |
| 3 | `03-request-second.json` | طلب ثانٍ على فاتورة أخرى | 201 |
| 4 | `04-sales-return-created.json` | `POST /v1/companies/company-1/invoices/:id/returns` | 201 + `audit_log` |
| 5 | `05-review-fulfilled.json` | قبول مع `salesReturnId` | 201 + `audit_log` |
| 6 | `06-refund-linked.json` | `POST .../aftercare/refunds` مرتبط بالطلب | 201 + `audit_log` |
| 7 | `07-projection-shows-fields.json` | `GET /v1/orders/:id` | 200 |

القيم المقروءة في الخطوة 7: `sales_return_number = "SR-COMPANY1-202611-000001"`،
`refund_state = "requested"`.

## 6. TASKS.json قبل/بعد (بند واحد فقط)

| الحقل | قبل | بعد |
|---|---|---|
| `software_complete` | false | **true** |
| `evidence` | `[]` | **7 مسارات** |
| `verified_subscopes` | `[]` | **5 عناصر** |
| `production_accepted` | false | **false** |
| `status` | RECONCILE_REMAINING_SCOPE | **لم يتغيّر** |
| بقية البنود (63) | — | **لم تُمسّ** |

صياغة الملف أُعيدت بنفس المسافة البادئة الأصلية كي يبقى الفرق محصورًا في بند
R23-03 (لا تنسيق شامل).

## 7. البوابات

| الوضع | قبل | بعد |
|---|---|---|
| `--mode audit` | 0 أخطاء · 40 | **0 أخطاء · 39** |
| `--mode preview` | 40 | **39** |
| `--mode production` | 90 | **89** |

## 8. معايير القبول

| الفحص | المتوقّع | الفعلي |
|---|---|---|
| `return-refund-isolation.test.mjs` | محذوف | ✅ محذوف (`git rm`) |
| `return-refund-link.test.mjs` | 12/12 | ✅ ضمن 1012/1012 |
| `return-refund-isolation-http.test.mjs` | 1/1 | ✅ 1/1 |
| `STATIC-ISOLATION-AUDIT.md` | كل استدعاء | ✅ 33/33 |
| `refund-summary.test.mjs` | ناجح | ✅ 2/2 |
| `evidence/` | 7 ملفات | ✅ 7 |
| `npm run build` / `lint` | 0 / 0 | ✅ 0 / 0 |
| `npm test` | ≥1011 · fail 0 | ✅ **1012 · 1012 pass · 0 fail** |
| preview / production | 39 / 89 | ✅ **39 / 89** |
| `software_complete` | true | ✅ true |
| `production_accepted` | false | ✅ false |
| الدمج | لا | ✅ لا |

## 9. الانحرافات

1. الحذف استلزم إزالة 3 حالات من الحزمة، فصار العدد 1012 لا 1013؛ صافي التغطية زاد
   (2 حالة summary + 1 HTTP قائمة).
2. `refund_state` ظهر `requested` لا `posted` لأن الخطوة 6 تُنشئ الاسترداد فقط بلا
   حدث تسوية؛ القيم `posted/not_sent/uncertain` مغطّاة في `return-refund-link.test.mjs`.
3. `orders.sales_invoice_id` في سكربت الأدلة يُربط بعد إدراج الفاتورة (`UPDATE`) لأن
   FK متبادل — هذا يوثّق سبب فشل الـfixture المحذوف بدلًا من إصلاحه.
4. `summary()`/`request`/`event` — الأخيران بلا اختبار مباشر (دَين معلن).

## 10. ما يبقى

- `production_accepted` لـ R23-03 (جهاز المالك).
- `LEGACY-R23-02` محجوب بسلسلة الاعتماد وجهاز المالك.
- 39 بندًا برمجيًا آخر مفتوح.
- لا دمج؛ `main` لم يُمسّ.

## 11. نقطة الاستئناف

الجولة 86 = قرار المالك: جلسة قبول على جهازه لـ`production_accepted`، أو بدء بند
جديد قابل للخفض البرمجي (39 متبقية).

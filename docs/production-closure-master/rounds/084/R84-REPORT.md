# R84 — تقرير الجولة (فحص شامل → تشغيل واحد → HTTP)

الفرع: `fix/production-closure-round-074` · خط الأساس: `b6333a5f577ddebc0abf53e175eb503b96f845a3`
البند: `LEGACY-R23-03` · الحالة: **مفتوح** · `software_complete = false` · `production_accepted = false`

## 1. ملخص تنفيذي

صفر إغلاق. الـfixture شُغِّل مرة واحدة فقط وسقط 3/3 بقيد FK (ترتيب إدراج)، فأُطلق
`R84-HALT.md` ولم يُمسّ `TASKS.json`. في المقابل: عيب منتج حقيقي في `summary()` أُصلح،
واختبار العزل على سطح HTTP نجح 1/1 بـ403. البوابات بقيت 40/90.

## 2. نتيجة الفحص الشامل

`FIXTURE-SCHEMA-AUDIT.md`: جرد 20 جدولًا و24 trigger من `sqlite_master` على قاعدة
مهاجَرة بالكامل (84 ترحيلًا)، و26 قيدًا مؤثرًا. **5 مخالفات** اكتُشفت وأُصلحت قبل
التشغيل الأول بدلًا من واحدة في كل تشغيل:

| # | القيد | المخالفة | الإصلاح |
|---|---|---|---|
| 1 | `orders.source_type CHECK` | `'manual'` | `'manual_admin'` |
| 2 | `invoice_draft_validate` | `orders.customer_id` = NULL | تمرير معرّف العميل |
| 3 | `journal_entry_insert_draft` | إدراج `posted` مباشرة | إدراج `draft` ثم UPDATE |
| 4 | `journal_post_validate` | لا سطور قيد | سطران متوازنان على حسابات posting |
| 5 | `user_company_access_creates_customer_account` | صف عميل ثانٍ ⇒ UNIQUE | إعادة استخدام الصف التلقائي |

قيد سادس متبادل (FK متأخر) لم يغطّه الجرد لأنه لا يظهر في جدول واحد — هو سبب الـHALT.

## 3. نتيجة 3/3 للعزل (service)

تشغيل واحد: `3 tests / 0 pass / 3 fail` — `FOREIGN KEY constraint failed`
عند `test/return-refund-isolation.test.mjs:53` (إدراج الطلب يشير إلى فاتورة لم تُدرج).
لا إعادة تشغيل.

## 4. نتيجة HTTP isolation

`return-refund-isolation-http.test.mjs`: `1 test / 1 pass / 0 fail` — exit 0.
GET = 403، POST review = 403، لا كتابة، لا صفّ audit عابر، ومالك الطلب يقرأ 200.

## 5. الدورة السباعية

**لم تُولَّد.** صفر ملف في `rounds/084/evidence/`. لم يُكتب أي JSON بديل يدويًا.

## 6. TASKS.json قبل/بعد

| الحقل | قبل | بعد |
|---|---|---|
| `software_complete` | false | **false** |
| `evidence` | [] | **[]** |
| `verified_subscopes` | [] | **[]** |
| sha1 الملف | `368c49be…` | `368c49be6fdd91f9022c36ae80c6f3f6082e4445` |
| `git diff b6333a5 -- TASKS.json` | — | **0 سطر** |

## 7. البوابات

| الوضع | exit | errors | software_open |
|---|---|---|---|
| `--mode audit` | 0 | 0 | 40 |
| `--mode preview` | 1 | 40 | 40 |
| `--mode production` | 1 | 90 | 40 |

لم تنخفض 40→39 ولا 90→89، كما هو متوقع بلا `software_complete`.

## 8. معايير القبول — أرقام فعلية

| الفحص | المتوقّع | الفعلي |
|---|---|---|
| `FIXTURE-SCHEMA-AUDIT.md` | موجود | ✅ 20 جدولًا / 26 قيدًا |
| `return-refund-isolation.test.mjs` | 3/3 | ❌ **0/3** |
| `return-refund-isolation-http.test.mjs` | ناجح | ✅ **1/1** |
| `rounds/084/evidence/` | 7 ملفات | ❌ **0** |
| `npm run build` | 0 | ✅ 0 |
| `npm run lint` | 0 | ✅ 0 |
| `npm test` | ≥1013، fail 0 | ⚠️ **1013 / 1010 pass / 3 fail / 0 skip** — exit 1 |
| بوابة audit | 0 أخطاء | ✅ 0 |
| بوابة preview | 39 | ❌ 40 |
| بوابة production | 89 | ❌ 90 |
| `software_complete` | true | ❌ false |
| `production_accepted` | false | ✅ false |
| الدمج | لا | ✅ لا |

## 9. الانحرافات (مقدَّمة)

1. `npm test` = 1013 لا ≥1013 مع fail 0: الثلاثة الفاشلة هي حالات العزل نفسها، لا أعطال
   جانبية — العدد 1013 مطابق للمتوقّع، والفشل هو الفشل المُعلَن.
2. الحالة الحقيقية للسلوك عبر HTTP هي **403** وليست 404؛ موثّقة في الاختبار.
3. `source_type` في الـfixture صار `manual_admin` — قيمة مسموحة من المخطط، لا تضعيف.
4. أُصلح عيب منتج (SQL في `summary()`) لم يكن في نطاق الجولة المعلن، لكنه شرط لازم
   للعزل؛ موثّق بمنشئه `bdfa6a3`.
5. الطبقة الخدمية بقيت حمراء: 3 إخفاقات في الحزمة الكاملة.

## 10. الالتزامات والرأس البعيد

انظر قسم الالتزامات أدناه في محادثة التسليم (SHA محلي/بعيد مُتحقَّق بـ`git ls-remote`).

## 11. ما يبقى

- إصلاح ترتيب الإدراج (FK) ثم تشغيل واحد نظيف، أو إسقاط الطبقة الخدمية.
- دورة الأدلة السباعية.
- `software_complete = true` (يفتحها).
- `production_accepted` (جهاز المالك) — لا يُغلق برمجيًا.
- `LEGACY-R23-02`: محجوب بسلسلة الاعتماد وجهاز المالك.

## 12. نقطة الاستئناف

الجولة 85: إصلاح ترتيب الإدراج فقط + تشغيل واحد، أو قرار المالك بالاعتماد على HTTP
وحده؛ ثم الأدلة، ثم `software_complete`. لا دمج قبل أدلة القبول.

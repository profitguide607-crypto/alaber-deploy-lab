# R79 — الترحيل 084 واستكمال المرحلة ب من LEGACY-R23-03

**الفرع:** `fix/production-closure-round-074` · **خط الأساس:** `d3ebc34` · **البند:** `LEGACY-R23-03` (مفتوح) · **التاريخ:** 2026-11-24
**الإغلاق هذه الجولة:** 0 · **`TASKS.json`:** لم يُمسّ

## 1. ملخص تنفيذي

أُضيف الترحيل 084 في التسلسل الموحَّد (عمودا ربط + ثلاثة فهارس + حاجز)، ورُبطت خدمة الاسترداد بالمرتجع، وأُضيف `idempotency_key` للمراجعة، ووُسِّع العرض بحقلين إضافيين. النتيجة: build 0، lint 0، **1003/1003 اختبارًا**، إقلاع `rows=84 last=084_return_refund_link integrity=ok fk=0`، والبوابات كما هي (0/40/90) بصفر إغلاق.

## 2. جدول الترحيل 084

| العنصر | التعريف | الغرض |
|---|---|---|
| `customer_refund_requests.customer_return_request_id` | `TEXT REFERENCES customer_return_requests(id) ON DELETE RESTRICT` قابل للعدم | ربط الاسترداد بطلب الإرجاع |
| `customer_refund_requests.sales_return_id` | `TEXT REFERENCES sales_returns(id) ON DELETE RESTRICT` قابل للعدم | ربط الاسترداد بمستند المرتجع القائم (015) |
| `customer_return_request_decisions.idempotency_key` | `TEXT` قابل للعدم، بلا backfill | مفتاح إعادة المحاولة للمراجعة (D5) |
| `refund_one_per_return_request` | UNIQUE جزئي على `(customer_return_request_id) WHERE ... IS NOT NULL` | استرداد واحد لكل طلب إرجاع |
| `refund_one_per_sales_return` | UNIQUE جزئي على `(sales_return_id) WHERE ... IS NOT NULL` | استرداد واحد لكل مستند مرتجع |
| `review_idempotency_once` | UNIQUE جزئي على `(request_id, idempotency_key) WHERE idempotency_key IS NOT NULL` | مفتاح واحد مرة واحدة لكل طلب |
| `refund_return_link_validate` | حاجز BEFORE INSERT (بادئة `refund_`) | يمنع الربط بمرتجع غير `fulfilled`، أو بشركة/فاتورة مختلفة |

لم يُمسّ 015 ولا 065، ولا backfill، ولا أي آلية حظر. عدد حراس `return_%` بقي **8** كما هو (`r23-return-contract.test.mjs:24` لم يتغيّر بايتًا).

## 3. تفصيل التعديلات

**خدمة الاسترداد** (`customer-refunds.service.ts`): نوع الإدخال صار يقبل `customerReturnRequestId?` و`salesReturnId?`؛ دالة `returnLink()` تُستدعى **داخل** المعاملة قبل `INSERT` (`:47` سابقًا) وترفض: ربطًا بطلب غير `fulfilled`، أو مستندًا لا يطابق قرار `fulfilled`، أو مستندًا خارج الفاتورة — والشركة تُشتق من الطلب نفسه فلا تُقبل شركة أخرى. غياب الحقلين = سلوك اليوم بلا استثناء (D2). `summary()` صار يُرجع `linked_return_id` للقراءة فقط.

**خدمة المراجعة** (`customer-return.service.ts`): `idempotencyKey?` في التوقيع؛ عند وجوده يُقرأ القرار المحفوظ **قبل** حارس CAS: نفس المفتاح + نفس المحتوى ← إعادة النتيجة بلا كتابة، ونفس المفتاح + محتوى مختلف ← `409`. عند غيابه: سلوك اليوم (CAS على `expectedRevision` + مطابقة تامة). المفتاح لا يدخل في `expectedRevision`، والترقيم صار `prior.revision+1` بدل `input.expectedRevision+1` ليبقى صحيحًا في مسار الإعادة.

**العرض** (`customer-return-projection.ts`): حقلان إضافيان `sales_return_number` (من مستند المرتجع أو `null`) و`refund_state` (`none|requested|posted|not_sent`)؛ `owner_account_id` و`customer_received_at` و`customer_return_policy` كما هي بلا تغيير.

**وحدة التحكم** (`customer-return.controller.ts`): `ReviewDto` يقبل `idempotencyKey` و`idempotency_key` (توافق التسمية) ويوحّدهما قبل الخدمة.

## 4. الالتزامات والرأس البعيد

| # | SHA | الرسالة |
|---|---|---|
| C1 | `ae6f1f5` | Add migration 084: refund-return link, indexes, review idempotency |
| C2 | `bdfa6a3` | Link refund service to return request and sales return |
| C3 | `7f5e271` | Add idempotency_key to review endpoint |
| C4 | `c6438ea` | Extend return projection with sales return and refund state |
| C5 | `acb8980` | Add return-refund link tests and move counters to 084 |
| C6 | (CONTINUITY) | Record round 79 checkpoint |
| C7 | (هذا التقرير) | Add round 79 report |

الرأس البعيد يُتحقّق بـ `git ls-remote` ويُذكر في ملخص الدردشة؛ `main` لم يُمسّ، ولا دمج.

## 5. معايير القبول — أرقام فعلية

| الفحص | المتوقّع | الفعلي |
|---|---|---|
| `npm run build` | 0 | **0** |
| `npm run lint` | 0 | **0** |
| `return-refund-link.test.mjs` | كل الحالات | **6/6** |
| `migration-policy.test.mjs` | 4/4 | **4/4** |
| الإقلاع على قاعدة فارغة | rows=84, last=084, integrity=ok | **rows=84, last=084_return_refund_link, integrity=ok, fk=0, newCols=2, idemCol=1, idx=3, trigger=1** |
| إعادة الإقلاع | 84 بلا تكرار | **rows=84, dups=0, integrity=ok** |
| `npm test` | ≥1001، fail 0 | **1003/1003، fail 0** |
| `r23-return-contract.test.mjs` | 5/5 و`:24` بلا تغيير | **5/5، الملف غير معدَّل** |
| `phone-registration…:99` | 084 | **`MIGRATION_MANIFEST.at(-1).id === '084_return_refund_link'`** |
| `check-line-limits.py` | 0 | **0** (39 تحذيرًا، لا ملف ≥500) |
| `check-clean-product-source.mjs` | 0 | **0** |
| `git diff --check` | 0 | **0** |
| بوابة audit | 0 | **exit 0، errors 0، sw 40** |
| بوابة preview | 40 لا تزيد | **exit 1، errors 40** |
| بوابة production | 90 لا تزيد | **exit 1، errors 90** |
| `TASKS.json` | لم يُمسّ | **لم يُمسّ** |
| الدمج | لا | **لا** |

## 6. الانحرافات

- **E1 — الإجمالي:** 1003 لا «≥1001»: 997 (R78) + 6 حالات جديدة.
- **E2 — خطأ بنيوي في البداية:** حاجز 084 كان يرفض **الاسترداد غير المرتبط** لأن فرع `NOT EXISTS` الثاني عمل حتى مع `customer_return_request_id` غير فارغ؛ صُحّح بـ `NEW.customer_return_request_id IS NOT NULL AND NOT EXISTS(...)` وأُثبت بالاختبار الأول (توافق خلفي).
- **E3 — ترقيم القرار:** كان `expectedRevision+1`؛ في مسار الإعادة (بلا كتابة) كان يمكن أن يكرّر رقمًا. صار `prior.revision+1`.
- **E4 — محاولتان أوليان:** 4 حالات حمراء ثم حالتان (توقّع مقياس 83 في اختبار الترقية، وذيل 083 في اختبار الاستيراد). عُولجت جذريًا لا بتخفيف التأكيدات.
- **E5 — `sales_return_number`:** عمود رقم المستند غير مؤكَّد الاسم في `015`؛ فالعرض يجرّب `return_number/number/code/document_number` ويُرجع `null` عند الغياب بدل اختلاق قيمة. **يحتاج تأكيدًا في 80.**
- **E6 — تسجيل 084:** أول تعديل آلي على `database.service.ts` لم يُكتب فعليًا (خرج نصي مضلِّل) فبقي السجل 83؛ أُعيد التسجيل وتحقّق `MIGRATIONS.length === 84`.

## 7. إجابة Q1–Q4

- **Q1 — مقبول.** اختبار المسار الصريح أُعيد كتابته ليختبر الإقلاع التلقائي؛ لا مسار صريح لاختباره.
- **Q2 — مقبول.** `upgrade-definition-schema-083.mjs` تبقى أداة ترقية/تحقّق يدوية اختيارية، وتوقّعها صار 84 (ذيل التسلسل).
- **Q3 — توضيح:** الرقم «82» في `native-account-keys-readonly.test.mjs` **صحيح في سياقه وليس تكرارًا**: الشيكة تبني مخططًا اصطناعيًا بـ 82 ترحيلًا **بقصد** لتثبت أن ربط مفاتيح الحساب يعمل **دون** جداول 083/084 (`previous = MIGRATIONS.filter(id < '083...')`, `length === 82`). أُبقي 82 وأُضيف تعليق يوضّح المصدر ونطاق ما يثبته. الترقية إلى 83 كانت ستُغيّر ما يثبته الاختبار.
- **Q4 — موثَّق.** الحالة 3 في `migration-policy.test.mjs` تقرأ `src/database.service.ts` بعد استبعاد الأسطر التي تبدأ بـ `//`، لأن تعليق السياسة يذكر الرمز المحذوف بالاسم كوثيقة لا كآلية؛ الاستبعاد مصرَّح في تعليق داخل الملف.

## 8. صفر إغلاق

`items_closed_this_round: 0`؛ `LEGACY-R23-03` يبقى `RECONCILE_REMAINING_SCOPE` / `software_complete: false`. البوابات حمراء (preview 40، production 90)، والترقية في `TASKS.json` لا تحدث قبل خضرتها.

## 9. أسئلة مفتوحة للجولة 80

- **Q5 — `sales_return_number`:** ما العمود المعتمد لرقم مستند المرتجع في `015`؟ (المُرجَّح `return_number` غير موجود؛ العرض حاليًا يُرجع `null`.)
- **Q6 — مزامنة العميل:** `sales_aftercare_posting.dart` لم يُحدَّث بالحقلين الجديدين (خارج نطاق المرحلة ب، خادم فقط). هل تُفتح جولة Flutter؟
- **Q7 — `refund_state='uncertain'`:** أحداث `customer_refund_events` تشمل `uncertain`؛ العرض يطويه إلى `requested`. هل يُضاف `uncertain` كحالة صريحة؟

## 10. نقطة الاستئناف

الجولة 80: الإجابة على Q5–Q7، ثم بدء إغلاق `LEGACY-R23-03` في `TASKS.json` **بعد** خضرة بوابتي preview/production فقط. لا ترحيل بعد 084 دون موافقة كتابية، لا دمج، لا `TASKS.json` الآن.

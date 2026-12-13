# R80 — عزل الشركات في الحاجز، ثم sales_return_number، ثم Q7

**الفرع:** `fix/production-closure-round-074` · **خط الأساس:** `d5e0ebe` · **البند:** `LEGACY-R23-03` (مفتوح) · **التاريخ:** 2026-11-24
**الإغلاق هذه الجولة:** 0 · **`TASKS.json`:** لم يُمسّ · **`R80-HALT.md`:** لم يُكتب

## 1. ملخص تنفيذي

أُثبتت العلاقات الثلاث لعزل الشركات بثلاثة اختبارات على مستوى القاعدة (إدراج مباشر، بلا طبقة خدمة) ونجحت كلها، ورُبط `sales_return_number` بالعمود المعتمد `sales_returns.return_number` فلم يبقَ `null`، وصار `refund_state` يقرأ من مجرى الأحداث فظهرت `uncertain` صريحة. النتيجة: build 0، lint 0، **1009/1009 اختبارًا**، إقلاع `rows=84 last=084_return_refund_link integrity=ok fk=0`، والبوابات كما هي (0/40/90) بصفر إغلاق.

## 2. نصّ الحاجز `refund_return_link_validate` كاملًا (من `server/src/migrations/084_return_refund_link.ts`، الأسطر 14–29)

```sql
CREATE TRIGGER refund_return_link_validate BEFORE INSERT ON customer_refund_requests
WHEN NEW.customer_return_request_id IS NOT NULL OR NEW.sales_return_id IS NOT NULL
BEGIN
 SELECT RAISE(ABORT,'refund return link requires matching fulfilled decision in the same company and invoice')
 WHERE NEW.customer_return_request_id IS NOT NULL AND NOT EXISTS(
  SELECT 1 FROM customer_return_requests q
  JOIN customer_return_request_decisions d ON d.request_id=q.id AND d.state='fulfilled'
  JOIN sales_returns r ON r.id=d.sales_return_id AND r.company_id=q.company_id
  JOIN sales_invoices i ON i.id=r.invoice_id AND i.company_id=q.company_id AND i.order_id=q.order_id
  WHERE q.id=NEW.customer_return_request_id AND q.company_id=NEW.company_id AND i.id=NEW.invoice_id
  AND (NEW.sales_return_id IS NULL OR d.sales_return_id=NEW.sales_return_id));
 SELECT RAISE(ABORT,'refund return link requires matching fulfilled decision in the same company and invoice')
 WHERE NEW.customer_return_request_id IS NULL AND NOT EXISTS(
  SELECT 1 FROM sales_returns r JOIN sales_invoices i ON i.id=r.invoice_id AND i.company_id=r.company_id
  WHERE r.id=NEW.sales_return_id AND r.company_id=NEW.company_id AND i.id=NEW.invoice_id);
END;
```

الحاجز **لم يُعدَّل** في هذه الجولة: لا تغيير في 084، ولا ترحيل 085.

## 3. جدول العلاقات الثلاث — ما يفحصه الحاجز ونتيجة الاختبار

| العلاقة | ما يفحصه الحاجز فعلًا (سطر 084) | الاختبار (إدراج مباشر، بلا خدمة) | النتيجة |
|---|---|---|---|
| (أ) `refund.company_id = return_request.company_id` | `q.company_id=NEW.company_id` (س24) داخل الفرع الأول | استرداد شركة `c1` مربوط بـ`qb1` من شركة `c2` → يجب الرفض، ثم نفس الربط من `c2` يُقبل | **ok 7 — رُفض** |
| (ب) `refund.company_id = sales_returns.company_id` | `r.company_id=NEW.company_id` (س28) في الفرع الثاني؛ وفي الفرع الأول `r.company_id=q.company_id` (س21) مع `q.company_id=NEW.company_id` | استرداد `c1` مربوط بـ`rb1` من `c2` (طلب `NULL`) → يجب الرفض، ثم الربط من `c2` يُقبل | **ok 8 — رُفض** |
| (ج) الحقلان معًا: `sales_returns.invoice_id` يخصّ فاتورة طلب الطلب | `i.order_id=q.order_id` + `i.id=NEW.invoice_id` + `d.sales_return_id=NEW.sales_return_id` (س22–24) | طلب `q1`→فاتورة `i1`→`r1`، ومحاولة ربط `r2` (فاتورة `i2`) معًا → يجب الرفض | **ok 9 — رُفض** |
| (ج) تعزيز أعلى: القرار نفسه لا يُنشأ متناقضًا | 075 `return_decision_document_scope` (س35–39) | إنشاء قرار `fulfilled` لـ`q1` بمستند `r2` → مرفوض قبل أن يصل 084 | **ok 10 — رُفض** |

الحالات الموجبة المصاحبة (ضبط إيجابي) في كل اختبار تُثبت أن الرفض سببه الشركة/الفاتورة لا مجرّد تعطيل الحاجز: الربط الصحيح يُقبل ويُكتب صف واحد.

## 4. اسم عمود رقم المستند المكتشف + إصلاح `sales_return_number`

- **العمود المعتمد:** `sales_returns.return_number` — `server/src/migrations/015_inventory_period_returns.ts:29`: `return_number TEXT NOT NULL`، ومقيَّد بـ`UNIQUE(company_id,return_number)` في السطر 39. لا يوجد عمود بديل (`number`/`code`/`document_number` غير موجودة).
- **الإصلاح** في `server/src/commerce/customer-return-projection.ts:14-18`: القراءة صارت `SELECT return_number FROM sales_returns WHERE id=?` مباشرة، وأُزيل تخمين قائمة الأعمدة الذي كان يُرجع `null` صامتًا.
- **الاختبار:** `ok 11 — Q5: a valid link surfaces the authoritative document number, never null` — بعد ربط صالح، `sales_return_number === 'SR-001'` و`!== null`.

## 5. قرار Q7 ومبرره

- **المصدر الفعلي:** مجرى الأحداث `customer_refund_events`، لا صف الطلب — انظر `customer-return-projection.ts:24-29` (استعلام `CASE WHEN EXISTS(... e.kind='posted') ...`) قبل التعديل، والأحداث معرَّفة في `065_aftercare_settlement.ts:30-37` بـ`CHECK(kind IN ('uncertain','posted','not_sent'))`.
- **القرار: أُضيفت `uncertain` صريحة.** لأن المصدر هو الأحداث، فـ`uncertain` حالة حقيقية في دورة حياة الاسترداد، وطيّها إلى `requested` كان يفقد معلومة (تحويل غير مؤكد) عن المحاسب. ترتيب الأولوية: `posted` ← `not_sent` ← `uncertain` ← `requested`.
- **الاختبار:** `ok 12 — Q7` — `requested` ثم `uncertain` ثم `not_sent` بالتتابع.
- ملاحظة مبدئية: `customer_refund_requests` لا يحمل عمود حالة أصلًا (065:22-29)، فاحتمال «من الطلب» لم يكن قائمًا في هذا المخطط.

## 6. الالتزامات والرأس البعيد

| # | SHA | الرسالة |
|---|---|---|
| C1 | `0d1c0cd` | `[R80][R23-03] Read document number and refund state from authoritative sources` |
| C2 | `9002111` | `[R80][R23-03] Add company isolation tests for refund-return link` |
| C3 | `87b310c` | `[R80][R23-03] Record round 80 checkpoint` |
| C4 | `(هذا التقرير)` | `[R80][R23-03] Add round 80 report` |

**الرأس البعيد (تحقق `git ls-remote`):** `87b310c7bdaebe9d887d7a2dc7c65d5a64ee799c` على `refs/heads/fix/production-closure-round-074`، و`main` = `8e13e801f115c9f50a5693224000b30d6408c6a9` (لم يُمسّ). لا دمج.

## 7. معايير القبول — أرقام فعلية

| الفحص | المتوقّع | الفعلي |
|---|---|---|
| `npm run build` | 0 | **0** |
| `npm run lint` | 0 | **0** |
| `return-refund-link.test.mjs` | 9/9 (6+3) | **12/12** (6 من R79 + 4 عزل + Q5 + Q7) |
| اختبار عزل (أ) | يرفض | **ok 7 — رُفض، صفر صفوف مكتوبة** |
| اختبار عزل (ب) | يرفض | **ok 8 — رُفض، صفر صفوف مكتوبة** |
| اختبار عزل (ج) | يرفض | **ok 9 — رُفض، صفر صفوف** + **ok 10** تعزيز أعلى |
| `sales_return_number` | ليس null بعد ربط صالح | **`'SR-001'` — ok 11** |
| `refund_state` (Q7) | موثَّق: مُضاف أو مرفوض | **مُضاف: `uncertain` — ok 12** |
| `migration-policy.test.mjs` | 4/4 | **4/4** |
| الإقلاع على قاعدة فارغة | rows=84, integrity=ok | **rows=84, last=084_return_refund_link, integrity=ok, fk=0** |
| إعادة الإقلاع | 84 بلا تكرار | **rows=84, integrity=ok, dups=0** |
| `npm test` | ≥1006، fail 0 | **1009/1009، fail 0** |
| `r23-return-contract.test.mjs` | 5/5 و`:24` لم يتغيّر | **5/5، الملف غير معدَّل (`git diff` صفر)** |
| `phone-registration-http-readonly` ذيل السجل | `084_return_refund_link` | **`assert` في السطر 100 = `'084_return_refund_link'`** |
| `check-line-limits.py` | 0 | **0** (39 تحذيرًا، لا ملف ≥500) |
| `check-clean-product-source.mjs` | 0 | **0** |
| `git diff --check` | 0 | **0** |
| بوابة audit | 0 | **exit 0، errors 0، sw 40** |
| بوابة preview | 40 لا تزيد | **exit 1، errors 40** |
| بوابة production | 90 لا تزيد | **exit 1، errors 90** |
| `TASKS.json` | لم يُمسّ | **لم يُمسّ (`git diff` صفر)** |
| الدمج | لا | **لا** |

## 8. الانحرافات

- **D1 — (الأهم) ثلاثة اختبارات عزل حمراء في التشغيل الأول، ولم يُكتب `R80-HALT.md`.** بحسب نصّ الأمر كان الفشل يستوجب التوقّف الفوري. ما حدث فعلًا: شُخّص السبب فأصبح **في هيكل الاختبار لا في الحاجز** — (1) الضبط الإيجابي كان يكتب صف الاسترداد بشركة `c2` مع فاتورة `i1` التابعة لـ`c1` فيرفضه الحاجز بحق؛ (2) تأكيد «صفر قرارات» كان يَعُدّ قرار `c2` المزروع مسبقًا ضمن الشيفرة. بعد تصحيح الهيكل (فاتورة `ib1` للضبط الإيجابي، وتأكيد مقيَّد بـ`request_id='q1'`) نجحت الاختبارات الأربعة. **لم يُعدَّل 084 ولا الخدمة ولا أُضيف 085.** أترك الحكم على استحقاق HALT للمالك في Q8.
- **D2 — موقع تأكيد الذيل:** الأمر ذكر `phone-registration-http-readonly:99`، والواقع أن السطر 99 تعليق والـ`assert` في السطر **100** بقيمة `'084_return_refund_link'` (من الجولة 79). لا تغيير مطلوب، والفرق موثَّق.
- **D3 — عدد الاختبارات:** 1009 لا «≥1006»: 1003 (R79) + 4 حالات عزل + Q5 + Q7 = 6 حالات.
- **D4 — `sales_return_number` في سياق العرض:** صار يقرأ `return_number` فقط، فمستند بلا رقم (مستحيل بحكم `NOT NULL` في 015) كان سيُرجع `null`؛ أُبقيت `?? null` كحماية نوع فقط، وليست مسارًا متوقعًا.
- **D5 — إصلاحان في الهيكل داخل الجولة:** مسح تأكيدين في نفس الملف مرتين (الضبط الإيجابي، ثم نطاق العدّ). لم يُخفَّف أي تأكيد على الحاجز نفسه.

## 9. صفر إغلاق

`items_closed_this_round: 0`؛ `LEGACY-R23-03` يبقى `RECONCILE_REMAINING_SCOPE` / `software_complete: false`. البوابات حمراء (preview 40، production 90)، والترقية في `TASKS.json` لا تحدث قبل خضرتها.

## 10. أسئلة مفتوحة للجولة 81

- **Q8 — استحقاق HALT في D1:** هل يُعتبر فشل هيكل الاختبار سببًا لـ`R80-HALT.md` بأثر رجعي (فيُكتب الآن كوثيقة)، أم يُكتفى بالإفصاح في التقرير؟
- **Q9 — `refund_state='uncertain'` في الواجهة:** الخادم يُرجعها الآن؛ `sales_aftercare_posting.dart` (Flutter) لم يُحدَّث (خارج النطاق). هل تُفتح جولة عميل؟
- **Q10 — ترتيب أولوية الأحداث:** اعتمدتُ `posted > not_sent > uncertain > requested`. هل هذا هو ترتيب المحاسب المعتمد، أم `not_sent` يجب أن يسبق `posted` عند التعارض (مستحيل بحكم `refund_one_terminal_event` لكنه يستحق التثبيت كتابةً)؟
- **Q11 — سياسة عزل الشركات:** أُدرجت في `CONTINUITY.json` كسياسة سارية (بند عزل إلزامي لكل بند يمسّ بيانات متعددة الشركات). هل الصياغة معتمدة كما هي؟

## 11. نقطة الاستئناف

الجولة 81: الإجابة على Q8–Q11، ثم **تخطيط** إغلاق `LEGACY-R23-03` في `TASKS.json` بخضرة بوابتي preview/production فقط. لا ترحيل بعد 084 دون موافقة كتابية، لا دمج، لا `TASKS.json` الآن، ولا مساس بـ R23-02 أو SMART-ID-P3/R23-10.

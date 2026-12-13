# مخطط حالة الاسترداد (R23-03) — R81 / Q10

النطاق: العلاقة بين `customer_refund_requests` و`customer_refund_events` (`065_aftercare_settlement.ts:26-37`)
كما تُعرض في `customer-return-projection.ts:21-31` وفي `customer-refunds.service.ts`.

المصدر الوحيد للحالة هو **مجرى الأحداث** لا صف الطلب. الحالة المشتقة تُحسب بـ`EXISTS` على الأحداث،
وبذلك لا تُفقد الأحداث المتأخرة ولا يُعاد كتابة أي صف.

## 1. الحالات

| الحالة | الشرط في المشروع | المصدر |
|---|---|---|
| `none` | لا يوجد استرداد مرتبط بفاتورة الطلب | `customer-return-projection.ts:33` |
| `requested` | صف `customer_refund_requests` بلا أي حدث | :30 (`ELSE`) |
| `uncertain` | حدث `kind='uncertain'` ومعه لا posted/not_sent | :27 |
| `not_sent` | حدث `kind='not_sent'` ومعه لا posted | :26 |
| `posted` | حدث `kind='posted'` (+ `journal_entry_id` + `evidence_reference` إلزاميين) | :25 |

## 2. التحولات المسموحة

```
none ──(إنشاء طلب استرداد)──► requested
requested ──► uncertain ──► posted
requested ──► posted
requested ──► not_sent
uncertain ──► not_sent
not_sent ──► posted        (تصحيح إداري بعد رفض/عدم التنفيذ — مسموح لأن not_sent ليس نهائيًا بنيويًا)
posted    ──► (لا شيء)
uncertain ──► (لا شيء) إن كان تكرارًا مطابقًا
```

## 3. هل `posted` نهائي؟

**نعم، نهائي على مستوى الحالة المعروضة**، وليس نهائيًا على مستوى الحدث نفسه:
- `065:36` فهرس فريد جزئي `refund_one_terminal_event ON customer_refund_events(request_id) WHERE kind IN ('posted','not_sent')`
  ⇒ لا يمكن أن يوجد **حدثان طرفيان مختلفان** لنفس الطلب. `posted` و`not_sent` متعارضان بنيويًا.
- `065:37` فهرس فريد `refund_journal_once ON (journal_entry_id) WHERE journal_entry_id IS NOT NULL`
  ⇒ لا يمكن أن يُربط قيد يومية واحد باستردادين.
- النسخ **الاثنان `posted`** مرفوض لأن الفهرس الفريد :36 يشمل `posted`؛ فالسؤال «هل يمكن حدثان posted؟» جوابه: **لا**، بالقيد لا بالكود.
- مع ذلك `posted` قد يُسبق بـ`not_sent`؛ عندها الحالة المعروضة تتبع `posted` لأن `CASE` يفحصه أولًا (:25) ⇒ الترتيب `posted > not_sent > uncertain > requested` هو ترتيب تغليب لا ترتيب زمني.

## 4. سلوك الأحداث المتأخرة

- حدث `uncertain` يصل بعد `posted`: **يُدرج** (لا قيد يمنعه) وتظل الحالة المعروضة `posted` لأن `CASE` يفحص `posted` أولًا.
- حدث `posted` يصل بعد `not_sent`: **مرفوض** بالفهرس الفريد :36 (تعارض حدثين طرفيين). التصحيح يقتضي إجراءً إداريًا لا كتابة حدث.
- حدث `not_sent` يصل بعد `posted`: **مرفوض** بنفس الفهرس.
- حدث `uncertain` مكرر: **مسموح** (لا فهرس). الحالة المعروضة لا تتغير. هذا سلوك مقصود: `uncertain` ملاحظة لا انتقال.
- لا حذف ولا تحديث لأي حدث: `customer_refund_events` تحت حراس الاستبدال والطلب (`065`) — تُسجَّل الأخطاء، لا تُعدَّل الحالات التاريخية.

## 5. أثر ذلك على عقد R23-03

- العرض يقرأ الحدث الأخير تغليبًا لا زمنيًا؛ لا يوجد عمود `state` في `customer_refund_requests` ليتعارض معه.
- `refund_state` قيمة **مشتقة** لا مخزَّنة ⇒ لا backfill مطلوب، ولا ترحيل جديد.
- الحالة `uncertain` مضافة في R80 وتحتاج قرار عرض في Flutter (Q9 مؤجَّل لجولة إغلاق البند في TASKS.json).

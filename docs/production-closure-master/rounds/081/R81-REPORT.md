# R81 — تحليل بوابات R23-03 وخطة الإغلاق

الفرع: `fix/production-closure-round-074` · خط الأساس: `c5251b9` · التاريخ: 2026-11-24
البند: `LEGACY-R23-03` — **مفتوح** · `TASKS.json`: **لم يُمسّ** · إغلاق: **0**
نوع الجولة: تحليل وتوثيق فقط — لا كود، لا ترحيل، لا Flutter، لا دمج، لا تعديل على منطق البوابات.

---

## 1. ملخص تنفيذي

`LEGACY-R23-03` يظهر في البوابات مرتين فقط (software_open + acceptance_open)، ومعه بند واحد عبر سلسلة الاعتماد (`LEGACY-R23-02`)؛ ما تبقّى من الـ40 والـ90 لا يخصّه.
الشروط الدقيقة للإغلاق ثلاثة حقول في `TASKS.json` يفحصها الحارس، وشرط رابع (قبول الإدارة الموثّق) لا يفحصه أي حارس لكنه منصوص في `remaining_acceptance` نفسه.
أصغر مسار واقعي = ثلاث جولات (82، 83، 84) بشرط مشاركة المالك في القبول؛ برمجيًا وحده لا يمكن إغلاقه.

---

## 2. جدول تصنيف البوابات (المهمة أ)

### 2.1 مخرجات البوابات (أرقام هذا الدور)

| البوابة | exit | passed | tasks | software_open | عدد الأخطاء |
|---|---|---|---|---|---|
| `--mode audit` | 0 | true | 64 | 40 | **0** |
| `--mode preview` | 1 | false | 64 | 40 | **40** |
| `--mode production` | 1 | false | 64 | 40 | **90** |

تفكيك الـ90: `software_open` **40** + `acceptance_open` **48** + `publication_not_authorized` **1** + `final_builds_not_authorized` **1**.
مجموعة أخطاء `software_open` في preview **مطابقة تمامًا** لمجموعة `software_open` في production (تحقّق آلي: `True`).

### 2.2 التصنيف المطلوب

| المصدر | العدد الكلي | يخصّ R23-03 صراحةً | عبر سلسلة الاعتماد (R23-02) | بنود أخرى | عام (بلا بند) |
|---|---|---|---|---|---|
| preview | 40 | **1** (`software_open:LEGACY-R23-03`) | **1** (`software_open:LEGACY-R23-02`) | 38 | 0 |
| production | 90 | **2** (software_open + acceptance_open) | **2** (software_open + acceptance_open لـR23-02) | 84 | **2** (`publication_not_authorized`, `final_builds_not_authorized`) |

مجاميع التحقق: preview = 1+1+38+0 = **40** ✓ · production = 2+2+84+2 = **90** ✓ (البنود الأخرى: 38 software + 46 acceptance = 84).

### 2.3 لماذا هذين التصنيفين

- **صراحةً:** الحارس يولّد خطأً لكل بند مفتوح بالمعرّف نفسه (`software_open:${t.id}` و`acceptance_open:${t.id}`)، فالمطابقة بالمعرّف لا بالكلمات.
- **عبر الاعتماد:** `LEGACY-R23-03.dependencies = ["LEGACY-R23-02","LEGACY-R23-04"]`. `R23-04` مُغلق (`ACCEPTED`, sw/pa = true) فلا يظهر؛ `R23-02` مفتوح بحالة `BLOCKED_BY_DEPENDENCY` فيظهر في البوابتين. أي إغلاق لـR23-03 فوق بند اعتماد مفتوح هو إغلاق هشّ.
- **عام:** `publication_authorized` و`final_builds_authorized` ليسا بندين بل قرارَي مالك على مستوى السجل؛ لا يُخفَّضان بأي كود.

### 2.4 شكل مخالفات `acceptance_open` (ما المطلوب فيها)

ليست اختبارات خارجية ولا توثيقًا منفصلاً؛ هي **`production_accepted !== true`** لكل بند. وشبكة الاختبار الخارجي (`external_test_matrix`) **كلها PASSED** (EXT-ANDROID-BIO، EXT-HOST-APPROVAL، EXT-REAL-BUSINESS، EXT-PLATFORM-LABS) ⇒ عدد `external_acceptance_open` = **0**. أي أن الـ48 كلها قبول مالك/دورة أعمال، لا اختبارًا تقنيًا غائبًا.

الحقول التي يقرأها الحارس فعلًا (`scripts/check-production-closure-master.mjs`): `id`, `dependencies`, `software_complete`, `production_accepted`, `evidence[]`, `external_test.state`, `blocking_for_preview`, `blocking_for_readiness`، وثلاثة مفاتيح سجل: `master_tasks_count`, `all_legacy_tasks_count`, `publication_authorized`, `final_builds_authorized`.

---

## 3. الشروط الدقيقة لإغلاق R23-03 (المهمة ب)

### 3.1 البند كما هو في المصدر (حرفيًا)

```
id: LEGACY-R23-03
title: إكمال عقد طلب إرجاع موحد للخادم وربط المراجعة بمستند المرتجع القائم
priority: P0 · phase: 3 · status: RECONCILE_REMAINING_SCOPE
dependencies: [LEGACY-R23-02, LEGACY-R23-04]
verified_subscopes: []
remaining_acceptance: ملكية الطلب وعزل الشركة وإعادة المحاولة؛ قبول/رفض موثق من الإدارة وربط الفحص والاسترداد دون تكرار
software_complete: false · production_accepted: false
evidence: [] · external_test: null · failure_history: []
legacy_status_preserved: SOURCE_VERIFIED_ACCEPTANCE_OPEN
blocking_for_production: true · external_dependencies: []
```

### 3.2 لإغلاق R23-03 يلزم

1. **`software_complete: false → true`** — يحرّر `software_open:LEGACY-R23-03` عند البوابتين.
2. **`evidence: [] → [مسارات موجودة فعليًا]`** — شرطان لا واحد: (أ) `software_without_evidence` يمنع `software_complete=true` بمصفوفة فارغة — *حارس في السجل لا في الملف فقط*؛ (ب) `missing_local_evidence` يتحقق أن كل مسار يُحلّ من `docs/production-closure-master/` وهو **ملف موجود** (`isFile()`)، أي `rounds/08x/evidence/*.json` حقيقية لا مسارات مُعلنة.
3. **`verified_subscopes` تُملأ** — لا يفحصها الحارس، لكن `do_not_reopen_verified_subscopes: true` يجعلها العقد الذي يمنع إعادة فتح النطاق؛ بند بلا نطاقات موثّقة = بند بلا سند.
4. **`production_accepted: false → true`** — شرط الحارس: `software_complete === true` **و** `external_test?.state !== 'NOT_EXECUTED'` (القيمة `null` تمرّ تقنيًا لأن `null?.state` = `undefined`). لا يجوز استغلال `null` كبديل عن القبول.
5. **`status` و`legacy_status_preserved`** — لا يفحصهما الحارس، لكن تغييرهما وحده دون 1–4 هو بالضبط «تغيير حالة JSON دون إصلاح» المحظور.
6. **`remaining_acceptance` قابل للاستيفاء** — «قبول/رفض موثق من الإدارة وربط الفحص والاسترداد دون تكرار»: يحتاج دورة أعمال موثّقة (قبول + رفض) ولا يحتاج ترحيلًا ولا تغيير عقد.
7. **`blocking_for_preview` / `blocking_for_readiness` يجب أن تبقى `true`** — تحويلها إلى `false` يولّد `unapproved_preview_exemption:LEGACY-R23-03` لأن الاستثناء محصور في `PCM-REL-01/02/03`.

**قاعدة عامة مكتشفة (تُوثَّق ولا تُستغل):** الحارس يفحص **خلوّ** رسم الاعتماد من الدورات فقط، ولا يفحص أن الاعتماد *مكتمل*. لذلك إغلاق R23-03 فوق R23-02 المفتوح يمرّ من البوابة. لن يُستعمل ذلك: الإغلاق المشروع يقتضي R23-02 مكتملاً برمجيًا أولًا.

---

## 4. خطة الإغلاق المقترحة (المهمة ج)

### 4.1 أصغر مسار

**قبول دورة أعمال حقيقي (بالبقر على الواجهات) → أدلة ملفات → حقلان في السجل.** لا كود منتج مطلوب لإغلاق البند؛ الكود المتبقي منه أُنجز في 77–80 (ترحيل 084، ربط الاسترداد، `idempotency_key`، `sales_return_number`، `refund_state`).

### 4.2 الجولات

| الجولة | تُنجز | تُخفّض | TASKS.json |
|---|---|---|---|
| **82** | دورة استرداد كاملة بالنقر: طلب إرجاع من العميل ← قرار إدارة (قبول بمستند + رفض موثّق) ← استرداد مرتبط ← إظهار `sales_return_number` و`refund_state` في الواجهة؛ عرض `uncertain` في Flutter (Q9)؛ إثبات عزل شركتين بالنقر | 0 (لا حقل يتغير) | لا يُمسّ |
| **83** | تحويل آثار 82 إلى `rounds/082/evidence/*` (ملفات موجودة)، ملء `verified_subscopes` بلا تعميم، `software_complete=true` | preview 40→**39**، production 90→**89** | يُمسّ: حقلان + أدلة |
| **84** | قبول المالك الموثّق (قبول+رفض) وتحويل `production_accepted=true` بعد خضرة 83 | production 89→**88** | يُمسّ: حقل واحد |

### 4.3 التقدير

**ثلاث جولات (82، 83، 84) — والإغلاق ممكن في 84 فقط إذا شارك المالك في القبول داخل 82/84.** بلا مشاركة المالك: الإغلاق **غير ممكن** بأي عدد جولات، لأن الشرط 6 (قبول الإدارة الموثّق) ليس برمجيًا.
الأثر على الإجمالي محدود بطبيعته: إغلاق R23-03 يخفض preview بمقدار 1 وproduction بمقدار 2 فقط؛ الـ38 والـ86 الباقية بنود أخرى.

### 4.4 تحفّظات — ما لا يُخفَّض برمجيًا

1. **قبول الإدارة (R23-03 نفسه):** نصّ `remaining_acceptance` يطلبه؛ لا حارس يمنحه.
2. **`publication_authorized` و`final_builds_authorized`:** قرار مالك على مستوى السجل؛ بلا إذن كتابي تبقى production ≥ 2 خطأ حتى لو صار كل بند مقبولًا.
3. **`LEGACY-R23-02` (اعتماد R23-03):** مفتوح `BLOCKED_BY_DEPENDENCY`؛ إغلاق 03 قبله يمرّ من الحارس لكنه يخالف سياسة `no_silent_deferrals`.
4. **بنود الإصدار (`PCM-REL-01/02/03`, `PCM-BUILD-01`, `PCM-DB-083`):** قبولها قرار إصدار/بناء، لا كود.
5. **`blocking_for_production: true` على R23-03** يبقى كما هو؛ لا يُخفَّض للتهرب من بوابة.

---

## 5. مخطط الحالة (Q10)

ملف مستقل: [`docs/production-closure-master/R23-03-REFUND-STATE-MACHINE.md`](../../R23-03-REFUND-STATE-MACHINE.md)

خلاصته: المصدر مجرى الأحداث لا صف الطلب؛ الحالات `none < requested < uncertain < not_sent < posted` ترتيب **تغليب** لا زمن؛ `posted` نهائي معروضيًا لأن `refund_one_terminal_event` (`065:36`) يمنع حدثين طرفيين، و**حدثان `posted` مستحيلان بالقيد**؛ `uncertain` المتأخر يُدرج ولا يغيّر الحالة؛ `posted` بعد `not_sent` مرفوض بالقيد ويحتاج تصحيحًا إداريًا؛ لا حذف ولا تحديث لأي حدث.

---

## 6. الالتزامات والرأس البعيد

| # | الالتزام | الموضوع |
|---|---|---|
| C1 | يُسجَّل بعد الدفع | مخطط حالة الاسترداد (Q10) |
| C2 | يُسجَّل بعد الدفع | `isolation_policy` في CONTINUITY (Q11) |
| C3 | يُسجَّل بعد الدفع | تقرير R81 |

الرأس البعيد: يُتحقق بـ`git ls-remote` بعد الدفع ويُثبَت في ملخص الدردشة وفي CONTINUITY.

---

## 7. معايير القبول — أرقام فعلية

| الفحص | المتوقّع | الفعلي | الحالة |
|---|---|---|---|
| `npm run build` | 0 | **0** | ✓ |
| `npm run lint` | 0 | **0** | ✓ |
| `npm test` | 1009/1009 fail 0 | **1009 tests / 1009 pass / 0 fail / 0 skipped** | ✓ |
| `--mode preview` | 40 (تُقرأ) | **40**, exit 1 | ✓ |
| `--mode production` | 90 (تُقرأ) | **90**, exit 1 | ✓ |
| ملف مخطط الحالة (Q10) | موجود في docs/ | `R23-03-REFUND-STATE-MACHINE.md` (54 سطرًا) | ✓ |
| CONTINUITY | `isolation_policy` مُضافة | مُضافة تحت `policy` مع `isolation_policy_source: R81/Q11` | ✓ |
| `TASKS.json` | لم يُمسّ | **صفر تغيير** | ✓ |
| الدمج | لا | لا | ✓ |

---

## 8. الانحرافات (مقدَّمة)

1. **`acceptance_open` = 48 لا 50.** الصياغة السابقة «40 + 50» لا تطابق البنية الفعلية: الـ90 = 40 `software_open` + **48** `acceptance_open` + **2** علمَي تفويض (`publication_not_authorized`, `final_builds_not_authorized`). الأرقام الكلية 40/90 لم تتغيّر؛ التصنيف الداخلي هو ما صُحّح.
2. **تصنيف «عام» = 2 وليس 0.** لو حُسب الـ50 السابق كله قبولًا لَبقي التصنيف بلا خانة لعلمَي التفويض؛ أُضيفا كخانة «عام» صريحة.
3. **`external_acceptance_open` = 0** خلافًا لِما قد يُفهم من «50 acceptance»؛ الأربعة كلها `PASSED`.
4. **اكتشاف أن الحارس لا يفحص اكتمال الاعتماد** (يفحص الدورات فقط) — موثَّق في §3.2 ولم يُستغل.
5. **لا `R81-HALT.md`**: لم يفشل أي اختبار إلزامي (build/lint/test/بوابات كلها بالأرقام المتوقعة).

---

## 9. الإغلاق

- بنود مغلقة هذا الدور: **0**.
- `TASKS.json`: **لم يُمسّ** (لا `software_complete`، لا `production_accepted`، لا `evidence`، لا `status`).
- لا ترحيل جديد، لا تعديل على 084 أو على منطق البوابات، لا Flutter، لا دمج، `main` بلا تغيير.

---

## 10. نقطة الاستئناف للجولة 82

بانتظار إقرار المالك لخطة §4 (أو تعديلها) واختيار مسار §4.3. لا تبدأ 82 قبل القرار.
عند الإقرار: 82 = دورة استرداد بالنقر + عرض `uncertain` في Flutter + أدلة قابلة للتحويل إلى مسارات `evidence` في 83؛ صفر تغيير في `TASKS.json` في 82.
القيود السارية: لا ترحيل بعد 084 دون إذن كتابي؛ HALT على أي فشل اختبار إلزامي؛ سياسة العزل المُثبَّتة في CONTINUITY.

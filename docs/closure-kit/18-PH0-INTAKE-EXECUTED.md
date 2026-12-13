# 18 — تنفيذ PH-0: بطاقة الاستلام مُعبَّأة فعلياً
## INTAKE CARD · EXECUTED · 2026-10-27

> **الحالة:** هذه البطاقة مُعبَّأة بأرقام مأخوذة من قراءة فعلية للملفات وتشغيل أدوات في نفس الجلسة. لا رقم مأخوذ من وثيقة قديمة.

---

## 1. بيانات المستودع

| البند | القيمة |
|---|---|
| الأرشيف المستلم | `Alaber-A26.20.206-main.zip` · 2,023,342 بايت (1.93 MB) |
| SHA | **غير متاح** — الأرشيف بلا مجلد `.git`؛ لا يمكن تسجيل SHA حتى يُدفع إلى مستودع |
| الفرع | غير موجود (snapshot) |
| المجلد الجذري | `Alaber-A26.20.206-main/` |

**🔴 ملاحظة حاكمة:** غياب `.git` يعني أن كل قاعدة «الأدلة على SHA واحد» (المادة 2) **غير قابلة للتحقق** حتى يُنشأ المستودع ويُدفع خط الأساس. هذه أول مهمة لا ثانيها: `T-0-02`.

---

## 2. الأرقام المُقاسة فعلياً

| # | البند | القيمة الفعلية | الأمر المُنفَّذ |
|---|---|---:|---|
| 1 | إجمالي الملفات | **632** | `find . -type f \| wc -l` |
| 2 | ملفات `app/lib` | **154** | `find app/lib -type f \| wc -l` |
| 3 | أسطر Dart | **28,580** | `find app/lib -name '*.dart' \| xargs wc -l \| tail -1` |
| 4 | ملفات `server/src` | **159** | `find server/src -type f \| wc -l` |
| 5 | أسطر TS | **11,122** | `find server/src -name '*.ts' \| xargs wc -l \| tail -1` |
| 6 | اختبارات الخادم | **41** ملفاً / **4,749** سطراً | `find server/test -name '*.mjs' \| wc -l` |
| 7 | اختبارات Flutter | **58** ملفاً | `find app/test -name '*.dart' \| wc -l` |
| 8 | الترحيلات | **58** (`001`…`058`) | `ls server/src/migrations \| wc -l` |
| 9 | الوثائق | **86** في `docs/` + **7** تدقيقات في الجذر | `ls docs \| wc -l` |
| 10 | ملف LICENSE | **غائب** 🔴 | `ls \| grep -i license` → لا نتيجة |
| 11 | أسرار مضمّنة | **0** نتيجة | فحص regex لـ`secret\|password\|api_key` بقيمة ≥12 حرفاً |
| 12 | ملفات ≥450 سطراً | **9 تحذيرات** · صفر ≥500 | `python3 scripts/check-line-limits.py` |

---

## 3. الملفات التسعة التي تجاوزت 450 سطراً (مُقاسة)

| # | الملف | الأسطر | التصنيف |
|---:|---|---:|---|
| 1 | `app/lib/core/localization/app_strings.dart` | 496 | قابلة للتقسيم بمجال |
| 2 | `app/lib/features/connect/connect_settings_screen.dart` | 496 | شاشة — تُقسَّم لودجت |
| 3 | `app/lib/features/catalog/catalog_admin_repository.dart` | 497 | مستودع — يُفصل storage/policy |
| 4 | `app/lib/features/catalog/catalog_repository.dart` | 491 | مستودع — يُدمج مع أعلاه أو يُفصل |
| 5 | `app/lib/features/accounting/manual_sales_screen.dart` | 488 | شاشة |
| 6 | `app/lib/features/cart/commerce_repository.dart` | 488 | مستودع |
| 7 | `server/src/commerce/commerce.service.ts` | 490 | خدمة — تُفصل checkout/pricing |
| 8 | `server/test/api.test.mjs` | 494 | اختبار — يُقسَّم بمواضيع |
| 9 | `server/test/commerce.test.mjs` | 485 | اختبار |

**حكم:** صفر ملف عند حد المنع (500) — المشروع نظيف من الفشل، لكن تسعة على الحد. هدف PH-2 هو صفر عند 450 لا 500.

---

## 4. حسم `G-0-A` (المستودع قابل للتشغيل)

| البند | النتيجة | الحكم |
|---|---|---|
| `.git` موجود | لا | 🔴 FAIL |
| `git status` نظيف | غير قابل للتقييم | 🔴 FAIL |
| SHA مسجّل | لا | 🔴 FAIL |
| `LICENSE` | لا | 🔴 FAIL |
| فحص أسرار | نظيف | ✅ PASS |
| حد الملفات | يعمل ونتيجته مسجّلة | ✅ PASS |

**VERDICT لـ PH-0: `OPEN`** — ثلاثة من ستة بنود فاشلة، وسببها واحد: المشروع وصل كأرشيف لا كمستودع.

---

## 5. الإجراء الحاكم (يُغلق G-0 في 30 دقيقة)

```bash
# 1) إنشاء المستودع ودفع خط الأساس
git init -b main
git add -A
git commit -m "chore(baseline): import Alaber-A26.20.206 snapshot [T-0-02]"
git remote add origin <REPO_URL>
git push -u origin main
git log -1 --format=%H   # ← هذا هو SHA الأساس، يُسجَّل في كل EV

# 2) الفرع التالي
git checkout -b phase/PH-0/baseline
```
**بعد تنفيذ هذا:** تُحدَّث هذه البطاقة بـSHA حقيقي، ويصبح كل ما تلاها قابلاً للتحقق.

---

## 6. تحديث سجل المهام

| Task | كان | صار | السبب |
|---|---|---|---|
| T-0-00 بطاقة الاستلام | OPEN | **CLOSED** (بلا SHA) | 12 رقماً مُقاساً موثّقاً في هذا الملف |
| T-0-02 إصلاح CI/مستودع | OPEN | **IN-PROGRESS** | الأمر جاهز في القسم 5؛ ينتظر تنفيذ مالك المستودع |
| T-0-01 LICENSE | OPEN | **IN-PROGRESS** | المسودة الكاملة في الملف `22` جاهزة للمراجعة القانونية |
| T-0-05 سجل العوائق | OPEN | **CLOSED** | `NB-001`…`NB-008` مُسجَّلة في الملف `24` |

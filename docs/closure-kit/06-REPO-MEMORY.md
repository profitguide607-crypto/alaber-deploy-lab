# 06 — ذاكرة المستودع ونقطة الاستمرارية
## (Repository Memory · كل ملف يُحفظ قبل الدفع، وكل جلسة تُغلق بذاكرة)

---

## 1. المبدأ

> **لا يوجد عمل على جهاز أحد.** كل ملف تنفيذ، كل تقرير، كل دليل، كل ملاحظة — له مكان ثابت في المستودع، **قبل** الدفع والدمج.

ذاكرة المستودع هي التي تسمح لمطور مختلف أن يكمل بعد أسبوع بلا سؤال. إن لم يكن الملف في مكانه، فهو غير موجود.

---

## 2. شجرة الذاكرة المعتمدة

```text
docs/_live/                     ← كل ما هو حيّ (يُدفع مع كل مهمة)
├── task-log.md                 ← نسخة مرآة من 03 (المصدر الرسمي في المستودع)
├── phases/
│   ├── PH-0-INTAKE.md
│   ├── PH-1-ENVIRONMENT.md
│   ├── PH-2-LF-ENGINE.md
│   └── ... (PH-3..PH-7)
├── evidence/                   ← ★ الأدلة (لا تُحذف أبداً)
│   ├── EV-0-01-license.md
│   ├── EV-2-09-outbox-worker.md
│   └── ...
├── reports/                    ← تقارير المراحل
│   ├── RPT-0.md
│   └── RPT-2.md
├── continuity/                 ← ★ نقاط الاستمرارية
│   ├── 2026-10-26-session-01.md
│   └── LATEST.md               ← أحدث نقطة (يُقرأ أولاً)
├── decisions/                  ← قرارات معمارية
│   ├── ADR-001-...md
│   └── ADR-INDEX.md
├── non-blockers/
│   └── NB-REGISTER.md          ← ★ سجل العوائق غير المانعة
├── no-regression/
│   └── LEDGER.md               ← ★ سجل عدم التراجع
└── handoff/
    └── FOR-NEXT-DEV.md         ← ★ ما يحتاجه المطور التالي الآن

artifacts/_incoming/            ← الملفات المولّدة قبل تصنيفها (مؤقت، لا يبقى)
artifacts/builds/<sha>/         ← مخرجات البناء (روابط/بصمات فقط، لا باينري كبير)
artifacts/reports/<sha>/        ← تقارير DAST/coverage/perf (ملفات نصية)
```

---

## 3. بروتوكول الحفظ قبل الدفع (Pre-Push Save Protocol)

قبل كل `git push`، تأكد أن هذه الخمسة موجودة ومحدّثة:

| # | الملف | محتواه الإلزامي |
|---|---|---|
| 1 | `docs/_live/task-log.md` | حالة المهمة الحالية + `IN-PROGRESS` قبل البدء |
| 2 | `docs/_live/evidence/EV-*.md` | الأمر + SHA + المخرَج + الحدود |
| 3 | `docs/_live/non-blockers/NB-REGISTER.md` | أي عائق ظهر أثناء العمل |
| 4 | `docs/_live/no-regression/LEDGER.md` | سلوك جديد محمي + اختباره |
| 5 | `docs/_live/handoff/FOR-NEXT-DEV.md` | ما يحتاجه التالي إن توقف العمل الآن |

**إن غاب أي منها:** لا تدفع. احفظ أولاً.

---

## 4. قالب نقطة الاستمرارية (Continuity Checkpoint)

يُحفظ في `docs/_live/continuity/YYYY-MM-DD-session-NN.md` ويُحدَّث `LATEST.md`:

```markdown
# CONTINUITY · 2026-10-26 · session-01

## الحالة
PHASE: PH-2 (IN-PROGRESS)
HEAD: <sha> · BRANCH: phase/PH-2/lf-engine · MERGED: no
VERIFIED-GATES: G-2-A PASS, G-2-B PASS
UNVERIFIED-GATES: G-2-C (يحتاج E3)

## ما أُنجز (لا تعده)
- T-2-01 سياسة local_first_policy.dart — EV-2-01 — 22/22 مصنّفة
- T-2-03 نقل 22 ملفاً إلى core/local_first — EV-2-03 — لا تغيير سلوك

## ما هو مفتوح
- T-2-02 مخطط typed — توقّف عند ترحيل 003 (قرار ADR-lite مطلوب)

## الخطوات الثلاث التالية
1. اعتماد ADR-004 لشكل جدول outbox
2. إكمال 003..009 في migrations
3. اختبار ترقية v1→v9

## ملفات يحتاجها التالي
app/lib/core/local_first/engine/local_first_policy.dart
app/lib/core/local_first/storage/local_database_migrations/migration_runner.dart
docs/_live/decisions/ADR-004-outbox-shape.md

## مزالق (لا تقع فيها)
- `local_database_schema.dart` القديم لا يزال مستورداً في 3 مواضع — لا تحذفه قبل تحديثها
- `sqlite3_flutter_libs ^0.6.0+eol` يمنع ترقية المخطط؛ رتّب مع T-5-09

## أسئلة معلّقة
- هل نحتفظ بـ`notification_outbox` باسمه أم نوحّد؟ (GAP-9) — يقرر: Architecture
```

---

## 5. قالب `FOR-NEXT-DEV.md` (يُحدَّث كل جلسة)

```markdown
# للمطور التالي

**اقرأ بهذا الترتيب:** 01-MASTER → 03-TASK-LOG → continuity/LATEST → ملف المرحلة.

**أنت الآن في:** PH-2، المهمة T-2-02.

**لا تعمل هذه:** (منجز ومُثبت)
- سياسة المسارات (T-2-01) · نقل الهيكل (T-2-03)

**اعمل هذه أولاً:**
- T-2-02a: الجداول 001..005

**تحتاج قراراً قبل البدء:**
- ADR-004 (شكل outbox) — غير معتمد بعد

**بيئتك:** استخدم E3 (`docker --platform linux/amd64`) — E1 غير متاح لك.
```

---

## 6. سياسة الملفات الثنائية (Binaries)

| النوع | القاعدة |
|---|---|
| APK/AAB | لا يُدفع. يُرفَع artifact في CI + يُسجَّل SHA-256 + اسم في `artifacts/builds/` |
| تغطية/تقارير | نصية فقط تُدفع (`coverage/lcov.info`, `report.json`) |
| لقطات شاشة | تُدفع للأدلة البصرية فقط، ≤300KB، تُضغط |
| قاعدة بيانات اختبار | لا تُدفع. تُولَّد من ترحيلات |
| نسخة احتياطية | لا تُدفع أبداً. تشفير + تخزين خارجي |

---

## 7. ما يُمنع في الذاكرة

- `TODO` بلا مالك وتاريخ.
- تقرير بلا SHA.
- دليل بلا أمر.
- «ملاحظات» عامة تُخفي عائقاً (العائق له `NB`).
- نسخة ثانية من نفس الملف (النسخة القديمة تُنقل إلى `99-ARCHIVE`).
- ملف حجمه ≥500 سطر (مادة 5 من الدستور).

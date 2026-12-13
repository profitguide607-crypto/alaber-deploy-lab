# 17 — القوالب المعتمدة (Templates)
## انسخها كما هي · لا تُنشئ صيغة موازية

---

## 17.1 بطاقة الاستلام (Intake Card)

```markdown
# INTAKE CARD · <YYYY-MM-DD>
REPO: <url> · ZIP: <name> · SHA: <40hex> · BRANCH: <name>

## أرقام مأخوذة من أدوات (لا من ذاكرة)
| # | البند | القيمة | الأمر |
|---|---|---|---|
| 1 | ملفات app/lib | | find app/lib -type f | wc -l |
| 2 | ملفات server/src | | find server/src -type f | wc -l |
| 3 | أسطر Dart | | find app/lib -name '*.dart' | xargs wc -l | tail -1 |
| 4 | أسطر TS | | find server/src -name '*.ts' | xargs wc -l | tail -1 |
| 5 | اختبارات خادم | | find server/test -name '*.mjs' | wc -l |
| 6 | اختبارات Flutter | | find app/test -name '*.dart' | wc -l |
| 7 | ترحيلات | | ls server/src/migrations | wc -l |
| 8 | LICENSE | | ls | grep -i license |
| 9 | أسرار مضمّنة | | grep -rniE "(secret\|password\|api_?key)\s*[:=]\s*['\"][A-Za-z0-9]{12,}" |
| 10 | ملفات ≥450 | | python3 scripts/check-line-limits.py |
| 11 | مسارات "جزئي" | | grep -c "جزئي" docs/OFFLINE-COVERAGE-MATRIX.md |

## الحكم الأولي
VERDICT: NO-GO
الدرجة المرجحة: <x.xx>/10
الفجوة الواحدة الحاكمة: <...>
```

---

## 17.2 تقرير بوابة (Gate Report)

```markdown
## GATE <G-n-X> · <اسم البوابة>
SHA: <sha> · DATE: <YYYY-MM-DD> · OWNER: <دور> · ENV-PATH: E1/E2/E3/E6

| # | البند | الأمر | النتيجة الحرفية | VERDICT |
|---|---|---|---|---|
| 1 | | | | PASS/FAIL/NOT-RUN |

VERDICT: PASS | FAIL
RESIDUAL: <ما لم يُغطَّ> → NB-<nn>
REPRODUCE: <خطوات إعادة التنفيذ من صفر>
```

---

## 17.3 سجل دليل (Evidence)

`docs/_live/evidence/EV-<phase>-<nn>-<slug>.md`

```markdown
# EV-2-09 · outbox worker crash recovery
TASK: T-2-04 · SHA: <sha> · DATE: <YYYY-MM-DD> · OWNER: <دور>

## الأمر
flutter test test/core/local_first/outbox_worker_test.dart

## المخرَج الحرفي
00:03 +18: All tests passed!    (18 passed, 0 failed)

## ما يُثبته
كتابة بلا شبكة تُحفظ ذرياً، والـoutbox يُطبَّق مرة واحدة بعد إعادة التشغيل.

## الحدود (صراحة)
- لم يُغطَّ تعارض delete/update  → NB-014
- لم يُختبر على جهاز فعلي

## إعادة الإنتاج
1. flutter pub get  2. <الأمر>  3. متوقع: 18 passed
```

---

## 17.4 تقرير إغلاق المرحلة (RPT-n)

```markdown
# RPT-2 · محرك Local-First
PHASE: PH-2 · TAG: v0.2.0-ph2 · SHA: <sha> · DATE: <YYYY-MM-DD>

## 1) ملخص (≤10 أسطر)
<ماذا تغيّر، وما صار مُثبتاً، وما بقي>

VERDICT: CLOSED | OPEN

## 2) البوابات
| Gate | النتيجة | EV |
|---|---|---|
| G-2-A | PASS | EV-2-01 |
| G-2-F | PASS | EV-2-12 |

## 3) المهام
| ID | الحالة | EV | SHA الدمج |
|---|---|---|---|

## 4) نُقل إلى مرحلة لاحقة
| المهمة | إلى | السبب |
|---|---|---|

## 5) العوائق غير المانعة
| NB | الوصف | المالك | يُغلق في |
|---|---|---|---|

## 6) المخاطر المتبقية
| الخطر | الأثر | المراقب |
|---|---|---|

## 7) سجل عدم التراجع
| السلوك المحمي | الاختبار |
|---|---|

## 8) أرقام المرحلة
| المؤشر | قبل | بعد |
|---|---|---|
| ملفات ≥450 | 9 | 0 |
| مسارات غير مصنّفة | 22 | 0 |
| اختبارات | | |

## 9) الدرجة المرجحة
المعادلة: Σ(درجة×وزن) = <x.xx> (كانت 5.99)

## 10) الفجوة الواحدة الحاكمة الآن
> <جملة واحدة>
```

---

## 17.5 نقطة الاستمرارية (Continuity)

`docs/_live/continuity/<date>-session-<nn>.md` + تحديث `LATEST.md`

```markdown
# CONTINUITY · <date> · session-<nn>
PHASE: <PH-n> (<حالة>) · HEAD: <sha> · BRANCH: <b> · MERGED: yes/no
GATES-VERIFIED: <...>   GATES-UNVERIFIED: <...>

## أُنجز (لا تعده)
- <T-id> · <سطر> · <EV>

## مفتوح
- <T-id> · <أين توقّف بالضبط>

## الخطوات الثلاث التالية
1. <...>
2. <...>
3. <...>

## ملفات يحتاجها التالي
- <path>

## مزالق
- <فخ تقني محدد>

## أسئلة معلّقة لمالك
- <سؤال> → يُقرّر بواسطة: <دور>
```

---

## 17.6 سجل عدم التراجع (No-Regression Ledger)

`docs/_live/no-regression/LEDGER.md`

```markdown
| # | السلوك المحمي | الاختبار الذي يحميه | منذ | SHA |
|---|---|---|---|---|
| NR-001 | outbox يكتب ذرياً | outbox_worker_test:test_atomic_write | PH-2 | <sha> |
| NR-002 | مسار /admin غير مسجّل = مرفوض | permission_policy_test | PH-0 | <sha> |
| NR-003 | operation_id مكرر بحمولة مختلفة = 409 | sync_replay_test | PH-3 | <sha> |
```
**قاعدة:** أي PR يحذف/يكسر سطراً = مرفوض آلياً.

---

## 17.7 سجل العوائق غير المانعة (NB Register)

`docs/_live/non-blockers/NB-REGISTER.md`

```markdown
| NB | الوصف | الأثر | المالك | التاريخ | يُغلق في | الحالة |
|---|---|---|---|---|---|---|
| NB-001 | 9 ملفات 450–500 سطر | صيانة | Tech Lead | 2026-10-26 | PH-2 | OPEN |
| NB-002 | sqlite3_flutter_libs +eol | توقف دعم | Flutter | 2026-10-26 | PH-2 | OPEN |
| NB-003 | لا امتداد iOS | منصة ناقصة | Mobile | 2026-10-26 | PH-6 | OPEN |
```
**في بداية كل مرحلة:** راجع القائمة — أي `NB` صار مانعاً الآن يجب ترقيته إلى مهمة.

---

## 17.8 قرار معماري (ADR)

`docs/_live/decisions/ADR-<nnn>-<slug>.md`

```markdown
# ADR-004 · شكل جدول outbox
التاريخ: 2026-11-08 · الحالة: معتمد · المالك: Architecture

## السياق
<المشكلة والقيد>

## الخيارات
| خيار | ميزة | عيب |
|---|---|---|
| A | | |
| B | | |

## القرار
<الخيار المختار>

## الأثر
- على المخطط: <...>
- على المزامنة: <...>
- على الأداء: <...>

## البديل إذا فشل
<...>

## معيار إعادة النظر
<متى نعيد فتح القرار>
```

---

## 17.9 سجل الجلسة (Session Close) — إلزامي

```text
SESSION-CLOSE · <YYYY-MM-DD> · PH-<n>
HEAD: <sha>   BRANCH: <branch>   MERGED: <yes/no>
GATES: PASS[<...>] FAIL[<...>] NOT-RUN[<...> + بديل]
TASKS: closed[<ids>] open[<ids>] deferred[<ids+سبب>]
NEXT-3: 1) ... 2) ... 3) ...
BLOCKERS: NB-.. (مالك/تاريخ) | لا شيء
FILES-FOR-NEXT: <paths>
DO-NOT-REDO: <ما أُنجز>
```

---

## 17.10 بطاقة المهمة (Task Card) — للمهام ≥ يوم عمل

```markdown
# T-2-04 · outbox مستقل
PHASE: PH-2 · OWNER: <دور> · EST: 2 أيام · DEPENDS: T-2-02

## السياق
<لماذا هذه المهمة، وما المشكلة الحالية بالدليل>

## نطاق
- داخِل: <...>
- خارِج: <...>

## معيار القبول (ثنائي)
1. <قابل للقياس>
2. <قابل للقياس>

## الملفات المتوقعة
<paths + تقدير الأسطر — كل ملف ≤250>

## الاختبارات المطلوبة
<أسماء الملفات والحالات>

## المخاطر
<...>

## سجل التنفيذ
| التاريخ | ما تم | SHA |
|---|---|---|
```

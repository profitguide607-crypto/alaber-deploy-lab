# 07 — بروتوكول Git: الفروع · PR · الاختبارات · الدمج · الوسم
## (لا إغلاق بلا دفع ودمج موثّق)

---

## 1. نموذج الفروع

```text
main            ← لا يُدفع إليها مباشرة. محمية. تُستقبل الدمج من develop عند إغلاق مرحلة.
develop         ← التكامل اليومي. كل PR يُدمج هنا.
phase/PH-n/<slug>   ← فرع المرحلة/المهمة (عمره ≤ 3 أيام)
hotfix/<slug>       ← إصلاح عاجل من main → يعود لـdevelop
chore/<slug>        ← صيانة (توثيق/سكربتات)
```

**قاعدة:** فرع واحد = مهمة واحدة (أو مجموعة مترابطة من نفس المرحلة). لا خلط مرحلتين في PR.

---

## 2. تسمية الـCommits (Conventional + معرّف المهمة)

```text
<type>(<scope>): <subject> [T-2-04]

type:  feat | fix | refactor | test | docs | chore | perf | security
scope: lf-engine | sync | accounting | auth | ci | docs | schema

أمثلة:
feat(lf-engine): add outbox store with atomic write [T-2-04]
test(sync): cover duplicate operation_id with different payload [T-3-02]
docs(closure): add RPT-2 with gate evidence [RPT-2]
```

**إلزامي:** `[T-x-yy]` في عنوان الـcommit. بدونه لا يُقبل الدمج (يُفحص آلياً).

---

## 3. قالب Pull Request (يُملأ كاملاً)

```markdown
## المهمة
T-2-04 · outbox مستقل

## ماذا تغيّر (سطر واحد لكل ملف)
- app/lib/core/local_first/outbox/outbox_store.dart (+148)
- app/lib/core/local_first/outbox/outbox_worker.dart (+96)
- server/test/... (لا تغيير)

## الدليل
EV-2-09 · SHA: <sha>
الأمر: flutter test test/core/local_first/outbox_worker_test.dart
النتيجة: 18 passed, 0 failed

## البوابات المتأثرة
- [x] flutter analyze
- [x] flutter test
- [ ] flutter build apk (NOT RUN — سيُغلق في PH-6 عبر E3)
- [x] check-line-limits

## المخاطر والتراجع
Rollback: revert commit واحد — لا تغيير مخطط
مخاطر: لا شيء خارجي

## عوائق غير مانعة
NB-014 · لا يغطي هذا التغيير تعارض delete/update — مالك: Sync, 2026-11-30

## سجل عدم التراجع
- outbox يكتب ذرية → outbox_worker_test:test_atomic_write
```

---

## 4. شيكات إلزامية قبل الدمج (Blocking Checks)

| # | الشيك | الأمر | الفشل يعني |
|---|---|---|---|
| 1 | حد الملفات | `python3 scripts/check-line-limits.py` | لا دمج |
| 2 | Type-check خادم | `npm run lint` في `server/` | لا دمج |
| 3 | اختبارات خادم | `npm test` | لا دمج |
| 4 | تحليل Flutter | `flutter analyze --no-fatal-infos` | لا دمج |
| 5 | اختبارات Flutter | `flutter test` | لا دمج |
| 6 | فحص الاعتماديات | `npm audit --audit-level=high` | لا دمج عند high/critical |
| 7 | معرّف المهمة | regex على عنوان الـcommit | لا دمج |
| 8 | وجود EV | ملف `evidence/EV-*.md` في نفس PR | لا دمج |
| 9 | تحديث السجل | `task-log.md` مذكور في diff | لا دمج |
| 10 | حماية سجل عدم التراجع | لم يُحذف سطر حماية | لا دمج |

**ملاحظة:** الشيكات 7–10 تُنفَّذ يدوياً في مراجعة PR حتى تُؤتمت. أتمتتها مهمة `T-7-*`.

---

## 5. الدمج

| النوع | الطريقة | السبب |
|---|---|---|
| فرع مهمة → `develop` | **Squash merge** | commit واحد لكل مهمة، تاريخ نظيف |
| `develop` → `main` | **Merge commit** + tag | يحفظ حدود المرحلة |
| `hotfix` → `main` | Squash ثم cherry-pick لـ`develop` | سرعة + اتساق |

**بعد كل دمج على `develop`:** شغّل البوابات الأساسية (1,2,3,4,5) على `develop` مرة. هذا هو "sha المرحلة".

---

## 6. الوسم (Tagging) — لحظة إغلاق المرحلة

```bash
git checkout main && git pull
git merge --no-ff develop -m "chore(release): close PH-2 [RPT-2]"
git tag -a v0.2.0-ph2 -m "PH-2 closed: LF engine · gates G-2-A..D PASS · RPT-2"
git push origin main --tags
```

**شروط الوسم:** البوابة الثانية في الملف `01` (القسم 2) مكتملة بالكامل.
**لا وسم = لا انتقال.**

---

## 7. حماية الفروع (إعداد مطلوب مرة واحدة)

```text
main:      require PR · require 1 approval · require status checks · no force push · no delete
develop:   require PR · require status checks · allow squash only
tags:      protected pattern v*-ph*
```

---

## 8. فحص آلي لمعرّف المهمة (سكربت جاهز)

`scripts/check-task-id.mjs`:
```javascript
const msg = process.argv[2] ?? '';
const ok = /\[(T|RPT|ADR|NB)-\d+(-\d+)?\]/.test(msg);
console.log(ok ? 'PASS: task id present' : 'FAIL: commit message needs [T-x-yy]');
process.exit(ok ? 0 : 1);
```
يُربط في `.githooks/commit-msg`.

---

## 9. ماذا لو فشل الدمج بعد الإغلاق

1. لا تحذف الوسم (للتوثيق).
2. أنشئ `hotfix`، أغلق، ثم أعِد الوسم `v0.2.1-ph2`.
3. سجّل الحادث في `RPT-2` قسم «إعادة فتح» مع السبب.
4. أضف سطر حماية في `LEDGER.md` يمنع التكرار.

---

## 10. جدول تتبع الدمج (يُحدَّث في `RPT-n`)

| المهمة | الفرع | PR | SHA الدمج | التاريخ | EV |
|---|---|---|---|---|---|
| T-2-01 | phase/PH-2/policy | #41 | `<sha>` | 2026-11-02 | EV-2-01 |
| T-2-03 | phase/PH-2/relocate | #42 | `<sha>` | 2026-11-05 | EV-2-03 |

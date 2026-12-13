# R78 — توحيد تسلسل الترحيل وإزالة آلية الحظر

**الفرع:** `fix/production-closure-round-074` · **خط الأساس:** `3b124af` · **البند:** `LEGACY-R23-03` (مفتوح) · **التاريخ:** 2026-11-24
**الإغلاق هذه الجولة:** 0 · **`TASKS.json`:** لم يُمسّ

## 1. ملخص تنفيذي

حُذفت آلية حظر الترحيل نهائيًا، فأصبح كل ترحيل — بما فيه 083 — يُطبَّق بالتسلسل عند الإقلاع، وحراسة السياسة مثبّتة في أربعة اختبارات. النتيجة: build 0، lint 0، **997/997 اختبارًا**، إقلاع `rows=83 last=083_native_definition_reconciliation integrity=ok fk=0`، وإعادة إقلاع بلا تكرار؛ البوابات كما هي (0/40/90).

## 2. جدول الملفات

**24 ملفًا معدَّلاً + 1 جديد = 25** (التوقّع «~15» أقل من الواقع — E1). «اختبارات متأثرة» = كتل `test(...)` المحتوية أسطرًا معدَّلة، محسوبة من `git diff -U0`.

| الملف | اختبارات متأثرة | نوع التعديل | السبب |
|---|---|---|---|
| `server/scripts/upgrade-definition-schema-083.mjs` | 1 | تعديل الأداة | كانت تستدعي الدالة المحذوفة؛ صارت تتحقق من النسخة وتنسخها فقط |
| `server/src/database.service.ts` | 1 | إزالة آلية الحظر | القائمة والاستثناء والـbreak والـgetter والمسار الصريح + تعليق سياسة |
| `server/test/backup-retain.test.mjs` | 2 | عدّاد ترحيلات | يقارن بـ MIGRATIONS.length |
| `server/test/backup.test.mjs` | 2 | عدّاد ترحيلات | يقارن بـ MIGRATIONS.length |
| `server/test/database.test.mjs` | 4 | عدّاد ترحيلات | ٤ مواضع عدّاد |
| `server/test/definition-schema-083-upgrade.test.mjs` | 3 | إعادة كتابة حالة | المسار الصريح أُزيل؛ الحالة تختبر رفض الإقلاع عند تصادم المخطط |
| `server/test/fixtures/native-account-key-host.mjs` | 1 | إصلاح توقّع | يتوقّع جداول 083 بعد التطبيق التلقائي |
| `server/test/fixtures/native-definition-journal.mjs` | 1 | الإصلاح المحوري | 82 ← 83 مع تعليق مبرِّر |
| `server/test/guest-account-link-migration-readonly.test.mjs` | 2 | عدّاد ترحيلات | MIGRATION_MANIFEST.length |
| `server/test/native-account-keys-readonly.test.mjs` | 2 | تثبيت 82 | الشيكة صناعية 82 بقصد؛ أُبقي 82 وأُضيف تعليق |
| `server/test/native-company-policy-readonly.test.mjs` | 1 | عدّاد ترحيلات | إزالة الطرح |
| `server/test/native-company-settings-readonly.test.mjs` | 1 | عدّاد ترحيلات | إزالة الطرح |
| `server/test/native-definition-journal-readonly.test.mjs` | 11 | إعادة كتابة دلالية | absent083 ← present083، 82 ← 83، عناوين صريحة |
| `server/test/native-definition-migration-readonly.test.mjs` | 2 | عدّاد ترحيلات | إزالة الطرح |
| `server/test/native-definition-reconciliation-migration-readonly.test.mjs` | 2 | إعادة كتابة دلالية | توقّع غياب جداول 083 ← توقّع وجودها |
| `server/test/native-identity-import-http-readonly.test.mjs` | 2 | عدّاد ترحيلات | إزالة الطرح |
| `server/test/native-identity-migration-readonly.test.mjs` | 2 | عدّاد ترحيلات | إزالة الطرح |
| `server/test/native-identity-reconciliation-migration-readonly.test.mjs` | 2 | عدّاد ترحيلات | إزالة الطرح |
| `server/test/native-permission-definition-journal-readonly.test.mjs` | 4 | إعادة كتابة دلالية | absent083 ← present083 + عنوان محدَّث |
| `server/test/native-permission-migration-readonly.test.mjs` | 2 | عدّاد ترحيلات | إزالة الطرح |
| `server/test/native-permission-reconciliation-migration-readonly.test.mjs` | 2 | عدّاد ترحيلات | إزالة الطرح |
| `server/test/phone-registration-http-readonly.test.mjs` | 2 | تعليق فقط | :99 بلا تغيير رقمي + تعليق التطبيق التلقائي |
| `server/test/restore.test.mjs` | 4 | عدّاد ترحيلات | إزالة الطرح |
| `server/test/sync-app-smoke-readonly.test.mjs` | 2 | عدّاد ترحيلات | map بدل الفلترة |
| `server/test/migration-policy.test.mjs` | 4 | ملف جديد 4 حالات | حراسة السياسة: لا قائمة حظر، تسلسل متّصل، لا break، إقلاع + إعادة إقلاع |

## 3. تفصيل `server/src/database.service.ts` (302 ← 286 سطرًا)

| العنصر | قبل | بعد |
|---|---|---|
| تعليق السياسة | — | أسطر 1–5 |
| `OWNER_DEFERRED_MIGRATIONS` | سطر 184 | محذوف |
| `OFFLINE_DEFINITION_MIGRATION` | سطر 185 | محذوف |
| `applyDefinitionReconciliationSchema()` | سطر 219 | محذوف |
| توقيع `runMigrations` | سطر 230 بمعامل `offlineMigration?` | بلا معامل |
| `break` على قائمة الحظر | سطر 262 | محذوف |
| getter `deferredMigrations` | سطر 288 | محذوف |
| `approvedCount` | سطر 190 | مقارنة بـ `MIGRATION_MANIFEST.length` فقط |

`MIGRATION_MANIFEST` والحشوات و`health()` والحراس دون مساس.

## 4. الالتزامات

| # | SHA | الرسالة |
|---|---|---|
| C1 | `a3c98200f5c34f12758f4e0953a36b894ec75565` | Remove owner-deferred mechanism; unify migration sequence |
| C2 | `75df8f056ce08f142f9f6dcb3d036c6dfd831b0e` | Update migration contracts to reflect the unified sequence |
| C3 | `9cebb7214b4be86e881cc72c73b3434e7e309e15` | Add migration-policy guard tests |
| C4 | `b5adcabea5128491f287a4b309b156f33da5b4c9` | Record unified migration policy in continuity |
| C5 | (هذا التقرير) | Add round 78 report |

## 5. معايير القبول — أرقام فعلية

| الفحص | المتوقّع | الفعلي |
|---|---|---|
| `npm run build` | 0 | **0** |
| `npm run lint` | 0 | **0** |
| `migration-policy.test.mjs` | 4/4 | **4/4** |
| الإقلاع على قاعدة فارغة | rows=83, last=083, integrity=ok, fk=0 | **rows=83, last=083_native_definition_reconciliation, integrity=ok, fk=0, has083=yes** |
| إعادة الإقلاع | 83 بلا تكرار | **rows=83, duplicates=0, integrity=ok** |
| `npm test` | 993/993 | **997/997، fail 0** |
| `rg` الرموز المحذوفة في `server/src` | صفر | **صفر** (ذكر وحيد في تعليق السياسة المطلوب) |
| `r23-return-contract.test.mjs` | 5/5 و`:24` بلا تغيير | **5/5، الملف غير معدَّل** |
| `phone-registration…:99` | كما هي + تعليق | **القيمة كما هي + تعليق التطبيق التلقائي** |
| `check-line-limits.py` | 0 | **0** (39 تحذيرًا) |
| `check-clean-product-source.mjs` | 0 | **0** |
| `git diff --check` | 0 | **0** |
| بوابة audit | 0 | **exit 0، errors 0، sw 40** |
| بوابة preview | 40 لا تزيد | **exit 1، errors 40** |
| بوابة production | 90 لا تزيد | **exit 1، errors 90** |
| `TASKS.json` | لم يُمسّ | **لم يُمسّ** |
| الدمج | لا | **لا** |

## 6. الانحرافات

- **E1 — الملفات:** 24+1 فعليًا لا ~15؛ سببها تكرار عدّاد الطرح في 19 ملف استعادة/نسخ/بصمة.
- **E2 — الإجمالي:** 997 = 993 + 4 جديدة؛ لم يُحذف اختبار، وثلاثة عناوين أُعيدت صياغتها دلاليًا فقط.
- **E3 — الأداة:** `scripts/upgrade-definition-schema-083.mjs` كانت تستدعي الدالة المحذوفة، فعُدّلت سطران وإلا فشل البناء.
- **E4 — `git diff --check` فشل أول مرة** بمسافة زائدة أدخلها تعديلي؛ أُزيلت بمسح `rstrip`.
- **E5 — محاولتان أوليان:** 5 حالات حمراء عُولجت جذريًا لا بتخفيف التأكيدات؛ النتيجة 997/997.
- **E6 — `round_completed` كان 76** رغم R77؛ صُحّح إلى 78 مع خط الأساس `3b124af`.
- **E7 — شيكة 82 الصناعية** في `native-account-keys-readonly` أُبقيت 82 بقصد (Q3).

## 7. أثر `CONTINUITY.json`

| الحقل | قبل | بعد |
|---|---|---|
| `round_completed` | 76 | 78 |
| `verified_this_round.migration_083_executed` | `false` | `true` |
| `next_round_plan.constraints` | «لا تشغيل 083…» | «كل الترحيلات تُطبَّق بالتسلسل…؛ قرار النشر منفصل» |
| `next_task` | `LEGACY-R23-03` | `LEGACY-R23-03 (المرحلة ب) — 084 وربط المرتجع` |
| `migration_policy` | — | `unified_sequence` / `owner_deferred_removed` / `new_migration_requires_written_approval` / `block_unblock_mechanism_forbidden` = true |
| `migration_lessons` | — | «لا تعتمد على آلية حظر… الحظر يخلق مشكلة الحظر/فكّ الحظر» |
| `items_closed_this_round` | — | 0 |
| `current_checkpoint` | R76 | R78 |

## 8. صفر إغلاق

`items_closed_this_round: 0`؛ `LEGACY-R23-03` يبقى `RECONCILE_REMAINING_SCOPE` / `software_complete: false` حتى إنجاز المرحلة ب في 79.

## 9. أسئلة تحتاج توضيحًا — للجولة 79

- **Q1 — بديل اختبار المسار الصريح:** أثبتُّ رفض المخطط المتصادم على **الإقلاع** (`new DatabaseService` يرمي، 82 صفًا بلا 083، ولا ملف ناتج) بعد حذف `applyDefinitionReconciliationSchema()`. التفسير المتحفّظ: عقد الرفض أهم من قناة النداء. **المطلوب:** قبول ذلك، أم إعادة مسار offline كأداة منفصلة؟
- **Q2 — مصير الأداة:** صارت «تحقّق + نسخ». **المطلوب:** إبقاؤها، أم إحالتها؟
- **Q3 — شيكة 82 الصناعية:** أبقيتُها لأن رفعها يغيّر ما تثبته. **المطلوب:** إبقاء 82، أم نقلها إلى 83؟
- **Q4 — الفحص النصي:** `migration-policy` يقرأ المصدر بعد استبعاد أسطر التعليقات لأن تعليق السياسة يذكر الرمز بالاسم. **المطلوب:** قبول الاستبعاد، أم نقل الرمز إلى وثيقة؟

## 10. نقطة الاستئناف

الجولة 79: ترحيل **084** (`084_return_refund_link.ts`) في التسلسل الموحَّد — عمودا الربط، فهرسان لا فهرس واحد، `idempotency_key` للمراجعة، وحاجز `refund_return_link_validate` (بادئة `refund_`) — ثم استكمال المرحلة ب، مع الإجابة على Q1–Q4. لا `TASKS.json`، لا دمج.

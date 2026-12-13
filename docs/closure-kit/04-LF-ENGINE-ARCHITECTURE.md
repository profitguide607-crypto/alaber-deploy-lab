# 04 — محرك Local-First: الهيكل المستهدف · خريطة الملفات · الفجوات
## (LF-ENGINE ARCHITECTURE — المعالجة الجذرية، لا الترقيع)

---

## 1. الفكرة الجوهرية: من «ملفات متناثرة» إلى «محرك واحد»

الوضع الحالي: منطق Local-First موزّع على **ثلاث حزم متجاورة** بلا واجهة موحّدة:

| الحزمة | الملفات | الأسطر | المشكلة |
|---|---:|---:|---|
| `app/lib/core/local_offline/` | 5 ملفات | 755 | عقد + seed + importer مختلطة بلا تجميع |
| `app/lib/core/database/` | 12 ملفاً | 1,431 | تخزين + نسخ + صيانة + cache + registry + factory في مستوى واحد |
| `app/lib/core/sync/` | 5 ملفات | 872 | النقل والمحرك والنماذج متجاورة |
| **الإجمالي** | **22 ملفاً** | **3,058** | **لا نقطة دخول واحدة، لا حالة موحّدة، لا سياسة قابلة للاختبار** |

**النتيجة العملية:** لا يمكن لأي مطور أن يجيب على سؤال «هل هذا المسار يعمل offline؟» من الكود — الجواب موجود فقط في وثيقة `.md`. وهذا سبب بقاء الـ22 مساراً «جزئياً».

---

## 2. الهيكل المستهدف (Target Tree)

```text
app/lib/core/local_first/
├── engine/
│   ├── local_first_engine.dart          ← الواجهة الوحيدة (init/status/write/read/sync/dispose)
│   ├── local_first_state.dart           ← sealed state: ready|degraded|offline|conflict|fatal
│   ├── local_first_policy.dart          ← ★ سياسة قابلة للتنفيذ: 22 مساراً enum(offline|online)
│   └── local_first_diagnostics.dart     ← عدّادات: pending, failed, conflicts, lastSyncAt
├── storage/
│   ├── local_database.dart              ← من core/database (430)
│   ├── local_database_factory.dart      ← + native/web/stub (4 ملفات)
│   ├── local_database_schema.dart       ← يُوسَّع إلى schema registry حقيقي
│   ├── local_database_migrations/       ← ★ جديد: ترحيلات التطبيق مرقّمة (GAP-2)
│   │   ├── 001_baseline.dart
│   │   └── migration_runner.dart
│   ├── local_entity_registry.dart       ← من core/database (69)
│   ├── local_entity_store.dart          ← من core/database (141)
│   ├── local_database_cache.dart        ← من core/database (39)
│   └── local_database_maintenance.dart  ← من core/database (267)
├── outbox/
│   ├── outbox_entry.dart                ← ★ جديد (GAP-3)
│   ├── outbox_store.dart                ← ★ جديد: جدول + ذرية + ترتيب
│   ├── outbox_worker.dart               ← ★ جديد: استهلاك + توقف آمن
│   └── outbox_retry_policy.dart         ← ★ جديد: backoff + dead-letter
├── conflict/
│   ├── conflict_policy.dart             ← ★ جديد (GAP-4)
│   ├── conflict_resolver.dart           ← ★ جديد
│   └── conflict_ui_bridge.dart          ← ★ جديد: عرض/حل من الواجهة
├── contracts/
│   ├── local_first_contract.dart        ← من local_offline (112)
│   ├── offline_mutation_contract.dart   ← من local_offline (89)
│   └── local_offline_config.dart        ← من local_offline (4) ← ★ يُحوَّل من stub إلى config حقيقي (GAP-7)
├── transfer/
│   ├── local_workspace_importer.dart    ← من local_offline (308)
│   ├── local_first_seed.dart            ← من local_offline (242)
│   └── local_database_backup.dart       ← من core/database (258)
├── support/
│   └── offline_repository_support.dart  ← من core/database (162)
└── sync/                                ← يُعاد ضمّه هنا كطبقة نقل (أو يبقى core/sync ويستدعي المحرك)
    ├── sync_engine.dart (157) · dio_sync_transport.dart (300)
    ├── manual_sales_invoice_sync_transport.dart (210)
    ├── sync_models.dart (105) · sync_providers.dart (100)
```

### الخادم (نفس المعالجة)
```text
server/src/sync-engine/
├── transport/    sync.controller.ts · sync.dto.ts
├── apply/        sync-domain-applier.ts · commerce-sync-applier.ts
├── locks/        (منطق sync_entity_locks — 047)
├── idempotency/  (منطق sync_push_idempotency — 035)
├── conflict/     (sync_conflict_resolutions — 035)
├── outbox/       notification-outbox (055)
└── manifest/     SYNC-ENGINE-MANIFEST.md ← ★ يجمع الترحيلات: 029, 035, 036, 047, 055
```

**قاعدة النقل:** النقل **لا يغيّر السلوك**. كل نقلة = commit منفصل + تشغيل الاختبارات + لا تغيير في imports العامة إلا عبر re-export. أي سلوك يتغيّر يُفصل في مهمة مستقلة.

---

## 3. الفجوات العشر المرصودة (بأدلة من الكود)

| # | الفجوة | الدليل | الأثر | الإغلاق |
|---|---|---|---|---|
| **GAP-1** | المخطط المحلي شبه فارغ | `local_database_schema.dart` = **27 سطراً**، وجدول واحد: `local_entity_registry` | لا قيود/فهارس لكل مجال → لا تكامل بيانات محلي | جداول typed لكل مجال + فهارس + CHECK |
| **GAP-2** | لا ترحيلات على جانب التطبيق | لا مجلد migrations في `app/lib`؛ الترحيلات 58 كلها في `server/src/migrations` | تحديث تطبيق قد يكسر قاعدة محلية قديمة | `local_database_migrations/` مرقّمة + اختبار ترقية |
| **GAP-3** | لا outbox مستقل في التطبيق | لا مجلد `outbox/`؛ الاعتماد على `sync_engine.dart` (157 سطراً) | كتابة غير ذرية محتملة + فقد عند crash | `outbox/` بأربعة ملفات + اختبار crash |
| **GAP-4** | لا حسم تعارض في التطبيق | الخادم فيه `sync_conflict_resolutions` (035)؛ التطبيق لا ملف conflict | تعارض غير مرئي للمستخدم | policy + resolver + UI bridge |
| **GAP-5** | السياسة في الوثائق لا في الكود | `docs/OFFLINE-COVERAGE-MATRIX.md` فقط | لا اختبار يمنع انحراف التصنيف | `local_first_policy.dart` + اختبار يغطي 22 |
| **GAP-6** | لا عقد مشترك بين Dart وTS | لا codegen؛ نماذج مكرّرة يدوياً | انحراف صامت بين الطرفين | schema واحد → توليد + اختبار توافق |
| **GAP-7** | `local_offline_config.dart` = **4 أسطر** | ملف شبه فارغ | لا إعداد حقيقي (مسارات/حدود/أعلام) | config كامل + تحقق عند الإقلاع |
| **GAP-8** | التعريف الضمني للمخطط | المخطط موزّع في كود `local_database.dart` | صعوبة المراجعة والترقية | schema registry صريح |
| **GAP-9** | مصطلحان لـ«outbox» | `sync_push_idempotency` (035) و`notification_outbox` (055) | التباس معماري | توحيد المصطلح + تسمية صريحة |
| **GAP-10** | لا dead-letter في التطبيق | لا جدول/ملف | فشل دائم يبقى معلّقاً بلا معالجة | جدول dead-letter + شاشة |

---

## 4. ترتيب التنفيذ داخل PH-2 (لا تُقدّم مهمة على أخرى)

| الترتيب | المهمة | السبب |
|---:|---|---|
| 1 | T-2-01 سياسة `local_first_policy.dart` | تعطي مقياساً موضوعياً لكل ما بعده |
| 2 | T-2-03 تجميع الهيكل (نقل بلا تغيير سلوك) | يقلّل التشتت قبل إضافة كود |
| 3 | T-2-02 مخطط typed + ترحيلات التطبيق | أساس كل شيء؛ إغلاق GAP-1/GAP-2/GAP-8 |
| 4 | T-2-04 outbox مستقل | إغلاق GAP-3/GAP-10 |
| 5 | T-2-05 حسم التعارض | إغلاق GAP-4 (يعتمد على 3+4) |
| 6 | T-5-09 استبدال حزمة `+eol` | قبل تثبيت المخطط |
| 7 | T-2-06 سيناريوهات القبول الأربعة | الإثبات النهائي للـ22 |

---

## 5. معيار خروج PH-2 (ثنائي)

```text
1. local_first_policy.dart يغطي 22/22 مساراً — اختبار يفشل عند إضافة مسار بلا تصنيف.
2. 9 مجالات لها جداول typed مع فهارس وقيود — واختبار تكامل.
3. migration_runner يعمل من فارغ ومن v1 → vN دون فقد — اختبار ترقية.
4. outbox_worker: كتابة بلا شبكة → crash → إعادة تشغيل → تطبيق مرة واحدة — اختبار.
5. conflict: تعارض واحد يُحل من الواجهة ويُسجَّل — لقطة + سجل.
6. صفر ملف ≥500 سطر في core/local_first (وباقي المستودع).
7. كل ملف من الملفات الـ22 القديمة إمّا منقول أو له تعليق `// moved to` — لا نسخة مزدوجة.
```

**لا يُغلق PH-2 بأقل من سبعة/سبعة.**

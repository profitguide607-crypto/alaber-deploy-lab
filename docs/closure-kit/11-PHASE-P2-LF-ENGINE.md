# 11 — المرحلة PH-2: محرك Local-First الجذري
## LF ENGINE · المدة: 15–20 يوماً · أعلى مرحلة تأثيراً

> **اقرأ مع هذا الملف:** `04-LF-ENGINE-ARCHITECTURE` (الهيكل المستهدف + الفجوات العشر).

---

## 1. بوابة الدخول
- PH-1 `CLOSED` + `v0.1.0-ph1` موسوم.
- بوابات Flutter قابلة للتشغيل (وإلا لا يمكن إثبات أي شيء هنا).

---

## 2. المبدأ الحاكم لهذه المرحلة

> **لا نُضيف ميزات. نُعيد ترتيب ما هو موجود في محرك واحد، ثم نُغلق الفجوات العشر.**

كل نقلة ملف = commit منفصل + اختبارات خضراء. ممنوع خلط «نقل» مع «تغيير سلوك» في نفس الـcommit.

---

## 3. المهام بالترتيب الصارم

### T-2-01 · سياسة Local-First في الكود (تُغلق GAP-5)
**المشكلة:** التصنيف موجود في `docs/OFFLINE-COVERAGE-MATRIX.md` فقط. لا شيء يمنع انحرافه.

**التنفيذ:**
```dart
// engine/local_first_policy.dart
enum OfflineCapability { offlineCapable, explicitlyOnline }

class LocalFirstPolicy {
  static const Map<String, OfflineCapability> _routes = {
    '/admin/catalog': OfflineCapability.offlineCapable,
    '/admin/reports': OfflineCapability.explicitlyOnline,
    // ... 22 مساراً
  };
  static OfflineCapability capabilityOf(String route) =>
      _routes[route] ?? throw StateError('Unclassified route: $route');
  static int get classifiedCount => _routes.length;
}
```
**اختبار إلزامي:** يفشل إن أضاف أحد مساراً بلا تصنيف (يمرّ على قائمة المسارات الفعلية من `app_router`).
**معيار القبول:** 22/22 مُصنَّف + اختبار انحراف + صفر `جزئي`.
**EV:** مخرَج الاختبار + عدد المسارات.

### T-2-03 · تجميع الهيكل (نقل بلا تغيير سلوك)
انقل الـ22 ملفاً إلى `core/local_first/{engine,storage,outbox,conflict,contracts,transfer,support}` حسب شجرة `04`.
- استخدم `re-export` للحفاظ على الـimports القديمة مؤقتاً:
  ```dart
  // core/database/local_database.dart (يبقى كواجهة انتقالية)
  export '../local_first/storage/local_database.dart';
  ```
**معيار القبول:** `flutter analyze` نظيف · كل الاختبارات خضراء · صفر ملف ≥500 سطر · لا نسخة مزدوجة.
**EV:** `git diff --stat` (يجب أن يظهر إعادة تسمية لا حذف+إنشاء) + مخرَج analyze/test.

### T-2-02 · مخطط typed + ترحيلات التطبيق (يُغلق GAP-1/GAP-2/GAP-8)
**الوضع الحالي:** `local_database_schema.dart` = **27 سطراً**، جدول واحد فقط (`local_entity_registry`).

**التنفيذ:** 9 مجالات، كل مجال بجدول typed + فهارس + CHECK:
| # | المجال | جداول مقترحة |
|---|---|---|
| 1 | الكتالوج والأسعار | `lf_products`, `lf_variants`, `lf_prices` (+ index on sku) |
| 2 | السلة والعناوين والطلبات | `lf_cart_lines`, `lf_addresses`, `lf_orders`, `lf_order_lines` |
| 3 | العملاء والتحصيل | `lf_customers`, `lf_receipts` |
| 4 | المخزون والمستودعات | `lf_stock_ledger` (append-only), `lf_warehouses` |
| 5 | الشراء | `lf_purchase_orders`, `lf_purchase_receipts` |
| 6 | القيود والفواتير والضرائب | `lf_journal_entries`, `lf_journal_lines`, `lf_tax_snapshots` |
| 7 | البنوك/المحافظ | `lf_bank_accounts`, `lf_payments` |
| 8 | المستخدمون والصلاحيات | `lf_permission_cache` (read-only cache) |
| 9 | الإشعارات والإعدادات | `lf_notifications`, `lf_settings` |

**قواعد إلزامية:** `PRIMARY KEY` = معرّف عميل (ULID/UUID) · `company_id` في كل جدول · `updated_at` + `server_version` · `deleted_at` (حذف ناعم) · لا `ALTER` بعد التطبيق (ترحيل جديد فقط).

**الترحيلات:** `storage/local_database_migrations/001..NNN` + `migration_runner.dart` بـ`PRAGMA user_version` + تشغيل داخل معاملة + منع النزول للخلف.
**معيار القبول:** ترحيل من فارغ PASS · ترحيل v1→vN PASS · فشل جزئي لا يترك حالة وسطى PASS · اختبار تكامل FK/CHECK PASS.
**EV:** مخرَج 4 اختبارات + `PRAGMA user_version` قبل/بعد.

### T-5-09 · استبدال الحزمة الميتة (يُغلق NB-002)
`app/pubspec.yaml` يحوي `sqlite3_flutter_libs: ^0.6.0+eol`. افحص البديل المدعوم المتوافق مع `sqlite3` الحالي، أو اكتب `ADR` بخطة ترحيل مؤجلة **بتاريخ**.
**معيار:** لا حزمة تحمل `+eol` في pubspec، أو ADR موقّع بتاريخ إغلاق.

### T-2-04 · outbox مستقل (يُغلق GAP-3/GAP-10)
**الملفات:** `outbox_entry.dart` · `outbox_store.dart` · `outbox_worker.dart` · `outbox_retry_policy.dart`.
**المخطط:**
```sql
CREATE TABLE lf_outbox (
  id TEXT PRIMARY KEY,
  company_id TEXT NOT NULL,
  entity_type TEXT NOT NULL,
  operation_id TEXT NOT NULL UNIQUE,   -- idempotency
  payload_hash TEXT NOT NULL,
  payload TEXT NOT NULL,
  state TEXT NOT NULL CHECK(state IN ('pending','inflight','failed','dead')),
  attempts INTEGER NOT NULL DEFAULT 0,
  next_attempt_at TEXT NOT NULL,
  created_at TEXT NOT NULL,
  last_error TEXT
);
CREATE INDEX ix_outbox_ready ON lf_outbox(state, next_attempt_at);
```
**قواعد:** الكتابة والـoutbox في **نفس المعاملة** · `operation_id` ثابت عند إعادة المحاولة · بعد N محاولات → `dead` + إشعار للمستخدم · العامل يتوقف بأمان عند `dispose`.
**معيار القبول:** كتابة بلا شبكة → crash متعمّد → إعادة تشغيل → اتصال → تطبيق **مرة واحدة** (لا تكرار) — اختبار آلي.
**EV:** مخرَج اختبار `outbox_worker_test` بعدد حالات ≥18.

### T-2-05 · حسم التعارض (يُغلق GAP-4)
`conflict_policy.dart`: القاعدة لكل نوع كيان (server-wins / client-wins / field-merge / manual).
`conflict_resolver.dart`: يقارن `server_version` و`updated_at` ويطبّق السياسة.
`conflict_ui_bridge.dart`: يعرض التعارض للمستخدم مع خيار (احتفظ بنسختي / نسخة الخادم).
**معيار:** تعارض واحد يُحلّ من الواجهة ويُسجَّل في جدول — لقطة + سجل.
**EV:** لقطة الشاشة + سطر السجل + الاختبار.

### T-2-06 · سيناريوهات القبول الأربعة (لكل وحدة offline)
| # | السيناريو | كيف يُثبت |
|---|---|---|
| 1 | طيران | تعطيل الشبكة → كتابة → ترى `pending` → إعادة الاتصال → تُطبَّق |
| 2 | إعادة تشغيل | كتابة → إغلاق قسري → فتح → البيانات موجودة والـoutbox سليم |
| 3 | تحديث تطبيق | ترقية مخطط v1→vN فوق بيانات موجودة → لا فقد |
| 4 | استعادة نسخة | تصدير → مسح → استيراد → تطابق كامل + outbox سليم |
**معيار:** 4/4 لكل وحدة مؤهلة offline. أي فشل = المهمة تعود `OPEN`.
**EV:** سجل سيناريو لكل وحدة (جدول 4×N).

---

## 4. بوابة الخروج (G-2)
```text
[ ] G-2-A  سياسة 22/22 + اختبار انحراف
[ ] G-2-B  9 مجالات typed + فهارس + قيود + تكامل
[ ] G-2-C  migration_runner من فارغ و v1→vN
[ ] G-2-D  outbox ذري + crash + idempotency (≥18 اختبار)
[ ] G-2-E  تعارض يُحلّ من الواجهة
[ ] G-2-F  صفر ملف ≥500 سطر (وفي core/local_first: ≤250 للملف الجديد)
[ ] RPT-2 + NB محدّث + وسم v0.2.0-ph2
```

---

## 5. تحديث الدرجة المتوقع بعد PH-2
| المجال | قبل | بعد | السبب |
|---|---:|---:|---|
| Offline-first والمزامنة | 4.5 | 7.0 | سياسة + مخطط + outbox + تعارض |
| المعمار | 7.0 | 8.5 | محرك واحد بحدود واضحة |
| جودة الكود | 7.5 | 8.3 | تفكيك الملفات الكبيرة |
| **المرجحة** | **5.99** | **≈6.75** | +0.76 |

---

## 6. أخطاء شائعة (تكلّف أسبوعاً)
1. **إضافة ميزة أثناء النقل** — يفقدك القدرة على عزل الخطأ.
2. **ترحيل بلا `user_version`** — يسبب تشغيلاً مزدوجاً صامتاً.
3. **outbox خارج معاملة الكتابة** — فقد بيانات عند crash (أخطر خطأ في المرحلة).
4. **`operation_id` متجدد عند كل محاولة** — تكرار في الخادم.
5. **الاعتماد على `local_database_schema.dart` القديم** — احذفه في النهاية أو ضعه كـ`deprecated` مع تعليق.

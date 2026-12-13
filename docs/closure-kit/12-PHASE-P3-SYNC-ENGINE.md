# 12 — المرحلة PH-3: محرك المزامنة والحسم
## SYNC ENGINE · المدة: 12–15 يوماً

---

## 1. بوابة الدخول
- PH-2 `CLOSED` + `v0.2.0-ph2` موسوم.
- outbox يعمل ويثبت idempotency محلياً.

---

## 2. تحليل الوضع الحالي (من الكود)

**الخادم يعرف جيداً:** `sync.service.ts` فيه `LOCK_LEASE_SECONDS = 30`، `LOCK_WAIT_MS = 5000`، إعادة قراءة بعد القفل، تجاوز الجهاز للنطاق = 403، وتعارض `operation_id` بحمولة مختلفة = 409.
**ترحيلات المزامنة:** `035_sync_transport` (sync_events, sync_push_idempotency, sync_conflict_resolutions) · `036_sync_company_scope` · `047_sync_entity_locks` · `055_notification_outbox` · `029_external_connectors`.
**الفجوة:** التطبيق بلا عقد typed مقابل، وبلا dead-letter، وبلا إثبات بعميلين على staging.

---

## 3. المهام

### T-3-01 · عقد مزامنة typed لكل كيان (يُغلق GAP-6)
أنتج `docs/_live/decisions/ADR-005-sync-contract.md` + مصفوفة:

| الكيان | مدعوم؟ | المالك | tenant | إصدار | تعارض | مصدر الحقيقة |
|---|---|---|---|---|---|---|
| product / variant / price | نعم | company | company_id | server_version | server-wins | الخادم |
| stock_ledger | نعم | company | company_id | append-only | لا تعارض | الخادم |
| order / cart_line | نعم | user | company_id | server_version | manual | الخادم للسعر |
| journal_entry | نعم | company | company_id | immutable | لا تعديل | الخادم |
| tax_policy | نعم | company | company_id | versioned | server-wins | الخادم |
| permission | لا (مشتق) | server | company_id | — | — | الخادم |
| notification | نعم (قراءة) | user | company_id | — | client-wins | الخادم |

**قاعدة إلزامية:** أي كيان غير مصنّف **يُرفَض** قبل وضعه في outbox (fail-fast عند الإدراج، لا عند الإرسال).
**معيار:** مصفوفة تغطي كل كيان في `local_entity_registry` + اختبار يرفض غير المصنّف.

### T-3-02 · twelve-failure ميثاق الاختبار (12 حالة)
على staging بعميلين مستقلين وبيانات اصطناعية:

| # | الحالة | المتوقع |
|---|---|---|
| 1 | بلا شبكة عند الكتابة | pending ثم تطبيق لاحق |
| 2 | انقطاع في منتصف الدفع | لا partial apply |
| 3 | إعادة إرسال نفس `operation_id` بنفس الحمولة | 200 idempotent، لا تكرار |
| 4 | نفس `operation_id` بحمولة مختلفة | 409، لا كتابة |
| 5 | جهاز من شركة أخرى | 403 |
| 6 | تعديل من عميلين على نفس السجل | حل واحد موثّق |
| 7 | حذف من عميل + تعديل من آخر | سياسة delete/update |
| 8 | crash بعد الكتابة قبل الـack | إعادة الإرسال آمنة |
| 9 | lease محجوز لجهاز ميت | انتظار 5ث ثم استرجاع |
| 10 | فشل دائم (خطأ 400) | dead-letter + إشعار |
| 11 | backoff بعد 429 | يتباطأ لا يتوقف |
| 12 | ترقية مخطط بين عميلين | لا كسر؛ ترحيل متوافق |

**معيار:** 12/12 بلا فقد ولا تكرار. أي فشل = `OPEN`.

### T-3-03 · dead-letter + backoff + شاشة أخطاء
- جدول `lf_outbox` بحالة `dead` بعد N محاولات.
- سياسة backoff: 2s → 8s → 30s → 2m → 10m → dead، مع jitter.
- شاشة `SyncIssuesScreen`: تعرض المعلّق/الفاشل/المتعارض + إجراء (إعادة محاولة / تجاهل / عرض التفاصيل).
**معيار:** فشل دائم يظهر للمستخدم مع إجراء فعّال — لقطة + اختبار widget.

### T-3-04 · قياس المزامنة (SLO)
سجّل: زمن تطبيق 100 عملية، عدد الطلبات، معدل الفشل، حجم الحمولة.
**معيار:** رقم قبل/بعد في `EV` (لا وصف).

---

## 4. بوابة الخروج (G-3)
```text
[ ] G-3-A  عقد typed لكل كيان + رفض غير المصنّف
[ ] G-3-B  12 حالة على staging بعميلين
[ ] G-3-C  dead-letter + backoff + شاشة
[ ] G-3-D  صفر فقد وصفر تكرار
[ ] RPT-3 + NB + وسم v0.3.0-ph3
```

---

## 5. الفخاخ
1. **اختبار التعارض على جهاز واحد** — لا يُثبت شيئاً؛ يلزم عميلان (حاويتان/متصفحان/جهازان).
2. **`operation_id` من `hash(payload)`** — يمنع إعادة الإرسال المشروعة بعد تغيير طفيف؛ استخدم معرّفاً ثابتاً لكل نية كتابة.
3. **إعادة المحاولة اللانهائية** — تُغرق الخادم؛ تحتاج سقفاً + dead-letter.
4. **الاعتماد على ترتيب الشبكة** — المزامنة يجب أن تكون idempotent بلا افتراض ترتيب.

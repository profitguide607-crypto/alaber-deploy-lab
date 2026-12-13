# سياسة الاحتفاظ بالبيانات — AlABER
**الإصدار:** 1.0 · **سارية من:** الجولة 90 · **المرجع:** `PCM-SEC-01` · **الحالة:** مُصدرة وملزمة

## 1. النطاق

تُطبَّق هذه السياسة على قواعد تشغيل الخادم (SQLite) ونسخها الاحتياطية وسجلات التطبيق. لا تُغيّر أي جدول أو ترحيل، وتُطبَّق بالقراءة والحذف فقط عبر `RetentionService.purgeExpired`.

## 2. الجدول الملزم

| الفئة | المدة | ما يُحذف | ما لا يُمسّ |
|---|---|---|---|
| بيانات تشغيلية منتهية (جلسات، تصاريح، إشعارات، مفاتيح تكرار) | **30 يومًا** بعد الانتهاء | الصف المنتهي | — |
| سجل التدقيق `audit_log` | **365 يومًا** كحد أدنى للاحتفاظ | **لا يُحذف تلقائيًا** | كل الصفوف |
| PII في السجلات (logs) | **صفر** | لا يُكتب أصلًا | — |
| رموز OTP | **صفر** | لا تُسجَّل ولا تُحفظ بعد الاستهلاك | التشفير في `chat_local_otp` |
| محتوى الدردشة | كما هو (سياسة الدردشة القائمة، `minimum_retention_years: 5`) | — | لا تمسّها هذه السياسة |
| المستندات المالية (فواتير، مرتجعات، استردادات، قيود) | **7 سنوات** | **لا يُحذف إطلاقًا** بواسطة التنظيف | كل الجداول المالية |
| هوية العميل (اسم/هاتف/عنوان) | **30 يومًا** بعد إغلاق الحساب أو آخر نشاط | **لم يُنفَّذ آليًا** — دين `D-10` | — |

## 3. الجداول المسموح تنظيفها (مطابقة حرفية لـ`RETENTION_PLAN`)

`guest_sessions` · `refresh_sessions` · `device_pairing_tickets` · `notifications` · `idempotency_records` · `chat_local_sessions` · `chat_local_otp` — كلها بمدة **30 يومًا** من `expires_at` (أو `created_at` لـ`idempotency_records`).

## 4. الجداول المحمية (تُرفض برمجيًا)

`audit_log` · `sales_invoices` · `sales_returns` · `sales_return_lines` · `customer_refund_requests` · `customer_refund_events` · `customer_refund_payout_references` · `customer_return_requests` · `customer_return_request_decisions` · `customer_order_receipts` · `journal_entries` · `journal_lines`

`assertPlanIsSafe` يرمي `RETENTION_PROTECTED_TABLE:<name>` إن أُضيف أي منها إلى الخطة مستقبلًا — أي أن الخطأ يفشل بصوت عالٍ لا بصمت.

## 5. ما لا تشمله السياسة

1. **حذف هوية العميل** بعد 30 يومًا من إغلاق الحساب — يحتاج تصميمًا (تعارض مع الفواتير المحفوظة 7 سنوات). دين **D-10**.
2. **النسخ الاحتياطية** — تُدار بسكربتات `db:backup` خارج هذه الدالة؛ جدولتها مسؤولية المالك.
3. **سجلات المضيف** (stdout/stderr، نظام الملفات، منصة النشر) — سياسة المضيف، دين **D-03**.
4. **الاحتفاظ التشغيلي في بيئات المالك** — الجدولة الفعلية لم تُفعَّل في الكود (انظر §6).

## 6. نقطة الاستدعاء (غير مجدولة في الكود بقرار)

`RetentionService.purgeExpired(dryRun, nowMs)` نقطة استدعاء واحدة موثّقة، تُنادى من مشغّل خارجي:

```bash
node -e "const {DatabaseService}=require('./dist/database.service');const {RetentionService}=require('./dist/common/retention.service');const s=new DatabaseService(process.env.SQLITE_DATABASE_PATH);console.log(new RetentionService(s).purgeExpired(false))"
```

الجدولة (cron/dayly) **مسؤولية المالك في النشر**؛ لم تُضف `setInterval` لأن أي مؤقّت داخل العملية يفسد الاختبارات ويخفي الحذف عن المراقبة.

## 7. التوقيع

| الحقل | القيمة |
|---|---|
| مُصدر السياسة | مالك النطاق (نصًّا في أمر الجولة 90) |
| تاريخ السريان | 2026-11-25 |
| التنفيذ البرمجي | `server/src/common/retention.service.ts` — `purgeExpired` + `assertPlanIsSafe` |
| إثبات | `server/test/retention-policy.test.mjs` — 5/5 |

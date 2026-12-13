# LOGGING-AUDIT — الجولة 89 (PCM-SEC-01)

جرد كل موضع تسجيل في `server/src`: **6 مواضع** في 5 ملفات.

| الملف:سطر | ما يُسجَّل | PII؟ | الحكم |
|---|---|---|---|
| `src/messaging/engine/chat-backup.service.ts:8` | `ALABER_LOCAL_BACKUP_FAILED` — رمز ثابت بلا جسم الخطأ | لا | سليم |
| `src/messaging/engine/chat-local-identity.ts:19` | `ALABER_LOCAL_OTP` + كائن JSON | **كان يُسجّل رمز OTP الخام** | **أُصلح: `code` → `redacted_code:'[redacted]'`** |
| `src/notifications/notifications.service.ts:26` | `Notification outbox drain failed` — رسالة ثابتة، بلا `error` | لا | سليم |
| `src/payments/payments.service.ts:23` | `Initial expired payment proof purge failed` | لا | سليم |
| `src/payments/payments.service.ts:26` | `Scheduled expired payment proof purge failed` | لا | سليم |
| `src/bootstrap-admin.ts:28` | رمز ثابت `BOOTSTRAP_ADMIN_FAILED` أو `BOOTSTRAP_ADMIN_EMAIL_REQUIRED` — التعبير يفحص **وجود** المتغير لا قيمته | لا (البريد لا يُطبع) | سليم |

## الإصلاح الوحيد

`chat-local-identity.ts:19` كان يطبع كود OTP في سجل الخادم عند `NODE_ENV=development` و`CHAT_DEV_OTP_CONSOLE=true`. استُبدل الحقل بقيمة ثابتة، وبقي المطوّر قادرًا على قراءة الرمز من `devCode()` عبر مسار HTTP محمي ببوابة التطوير نفسها. **لم يتغيّر منطق المصادقة ولا الحراسة ولا الإعدادات.**

## اختبار الانحدار

`server/test/pii-log-hygiene.test.mjs` — 4/4: (1) لا حقل `code` خام، (2) البوابة المزدوجة باقية، (3) الفحص يمسح فعلًا >100 ملف مصدر (يمنع النجاح الفارغ)، (4) لا موضع تسجيل يُدرج هاتفًا/بريدًا/اسمًا/كلمة مرور/توكن.

## ما يبقى مفتوحًا (لا ادّعاء)

- Nest يعمل بمسجّل افتراضي بلا serializer موحّد: أي استثناء غير متوقع قد يطبع رسالة تحتوي قيمة. لم يُثبت العكس → **D-01**.
- أعلام بيئة النشر الفعلية غير مرئية من هنا → **D-02**.
- سياسة الاحتفاظ بسجلات المضيف غير محدَّدة → **D-03**.

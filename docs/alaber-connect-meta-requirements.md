# متطلبات Meta الرسمية لميزة AlABER Connect

تمت مراجعة الوثائق الرسمية في 17 أكتوبر 2026 لتحديد مسار الربط الآمن.

- رسائل WhatsApp Cloud API تُرسل إلى مسار Graph API يتضمن `phone-number-id`، ويجب أن يكون إصدار Graph API قابلاً للتهيئة. مثال Meta الحالي في دليل البدء يستخدم `/messages`، بينما دليل Embedded Signup الحالي يحدد `v25.0` كالإصدار الأحدث في أمثلته. لا تثبّت إصدار Graph في الكود؛ اضبطه عبر البيئة ثم حدّثه وفق دورية إصدارات Meta.
- يوقّع Meta Webhook الترويسة `X-Hub-Signature-256` بصيغة `sha256=...` باستخدام HMAC-SHA256 ومحتوى الطلب الأصلي مع App Secret. يجب التحقق من التوقيع على raw body، وإزالة التكرار لأن Meta قد يعيد التسليم عند عدم إقرار `200 OK`، وقد تصل دفعات كبيرة.
- Embedded Signup v2 وv3 انتهى دعمهما في 15 أكتوبر 2026. يجب بناء/تفعيل v4 فقط. يحتاج المسار إلى تطبيق Meta، تكوين Facebook Login for Business جديد، JavaScript SDK، HTTPS ونطاقات مسموح بها، `config_id`، وصلاحيات/مراجعات Meta المناسبة. بعد رجوع `waba_id` و`phone_number_id` وexchangeable code، يجب إكمال تبادل الرمز والاشتراك بالـ webhooks من الخادم.
- تتطلب الوثائق أن يكون مزود الحلول Solution Partner أو Tech Provider، وأن يحصل التطبيق على الصلاحيات المتقدمة المطلوبة بحسب المنتج. شاشة إدخال الرمز اليدوي تظل fallback، ولا تُعد بديلاً عن Embedded Signup للتفعيل الذاتي العالمي.

لذلك يجب أن يبقى OAuth معطلاً ما لم تُهيّأ إعدادات v4 كاملة وتُختبر. لا تُسجل رموز OAuth أو رموز وصول التجار أو بيانات Webhook.

## المصادر الرسمية

- [WhatsApp Cloud API Get Started](https://developers.facebook.com/documentation/business-messaging/whatsapp/get-started)
- [Meta Graph API Webhooks: Getting Started](https://developers.facebook.com/docs/graph-api/webhooks/getting-started/)
- [WhatsApp Embedded Signup overview](https://developers.facebook.com/documentation/business-messaging/whatsapp/embedded-signup/overview)
- [WhatsApp Embedded Signup version 4](https://developers.facebook.com/documentation/business-messaging/whatsapp/embedded-signup/version-4)
- [WhatsApp Embedded Signup implementation](https://developers.facebook.com/documentation/business-messaging/whatsapp/embedded-signup/implementation)

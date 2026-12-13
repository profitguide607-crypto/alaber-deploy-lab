# جاهزية الموصل الخارجي

## الحالة

تمت إضافة طبقة موصل عامة قبل اختيار المزود. لا يوجد أي مزود مفعّل ولا تُرسل طلبات خارجية في الوضع الافتراضي.

بدأت المرحلة 3 بدفعة داخلية صغيرة: `status` يفصل الإعداد عن التحقق والتشغيل، ويظل `verified` و`operational` false لعدم وجود اختبار مزود معتمد. تصنيف أخطاء التشغيل لا يحتفظ برسائل الاستثناء الخام. هذه ليست adapter لمزود تجاري ولا إثبات اتصال.

- التهيئة عبر متغيرات البيئة فقط؛ لا تُخزّن مفاتيح API في SQLite أو Git.
- `EXTERNAL_CONNECTOR_ENABLED=false` هو الوضع الافتراضي.
- `GET /v1/connectors/external/status` يعرض الجاهزية دون كشف السر.
- يفصل status بين `configured` و`verified` و`operational`؛ لا توجد آلية تحقق مزود أو اتصال حي معتمدة حالياً، لذا `verified=false` و`operational=false` حتى عند اكتمال التهيئة.
- `POST /v1/connectors/external/plan` يسجل خطة idempotent ولا ينفذ اتصالاً خارجياً.
- التنفيذ البرمجي الداخلي يدعم bounded retry وpolicy version وrequest fingerprint وسجل حالات SQLite، لكنه لا يصبح قابلاً للاستدعاء الخارجي قبل اكتمال إعداد المزود.
- رموز أخطاء التشغيل المخزنة هي تصنيفات ثابتة آمنة؛ لا تُحفظ رسائل استثناء المزوّد الخام أو محتوى الاستجابة.

## آخر خطوة عند اختيار المزود

1. اعتماد المزود وعقد payload والموارد ونسخة policy.
2. إنشاء مفاتيح Staging في secret manager.
3. ضبط `EXTERNAL_CONNECTOR_ENABLED=true` و`EXTERNAL_CONNECTOR_TYPE` و`EXTERNAL_CONNECTOR_BASE_URL` و`EXTERNAL_CONNECTOR_API_KEY`.
4. تشغيل اختبار اتصال محدود على Staging فقط.
5. اختبار retry/idempotency/oversell وreconciliation.
6. اعتماد نتيجة الاختبار، ثم تفعيل الإنتاج بمفتاح منفصل.

لا تُعتبر الطبقة موصلًا تجاريًا مكتملًا قبل تنفيذ adapter خاص بالمزود بعد اعتماد العقد.

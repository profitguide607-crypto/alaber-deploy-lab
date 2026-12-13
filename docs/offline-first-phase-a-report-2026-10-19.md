# تقرير المرحلة A — أساس Offline-first ونسخة العميل

## ما نُفذ في هذه الدفعة

أضيفت إلى `LocalDatabase` جداول تشغيل أولية منفصلة عن `cache_entries`: `sync_metadata` لمعرّفات الجهاز وcursor، و`sync_operations` لطابور outbox، و`sync_conflicts` لحفظ التعارضات، و`entity_records` لتخزين نسخ الكيانات المحلية. أضيفت واجهات enqueue idempotent، القراءة المحدودة، تغيير الحالة، عداد العمليات، وحفظ entity record.

أضيف اختبار SQLite يثبت بقاء العملية بعد إعادة الفتح، عدم تكرار العملية عند إعادة إدخال نفس `operation_id`، انتقال العملية إلى applied، وتخزين كيان محلي.

أضيفت نقطة تشغيل `main_customer.dart` وRouter مستقل `customer_app.dart`. هذا المسار لا يستورد شاشات الإدارة أو مسارات `/admin/*`، ويضم المتجر، الفئات، تفاصيل المنتج، السلة، الطلبات، الحساب وتسجيل الدخول.

تغير Android applicationId إلى `com.alaber.customer` عند تمرير `ALABER_CUSTOMER_BUILD=true`، وأصبح Workflow يبني Web وAPK للإدارة والعميل في artifacts منفصلة، مع بقاء مسار الإنتاج يستخدم التوقيع المحمي نفسه للنسختين.

## ما لم يُنفذ بعد

هذه الدفعة لا تعني أن النظام Offline كاملًا. لم يُوصل outbox بالمستودعات الحالية، ولم يُنفذ SyncEngine أو `push/pull/resolve` في الخادم، ولم تُسجل أحداث التغيير داخل خدمات المجالات، ولم تُنفذ سياسات التعارض أو backup/restore الخاص بـEdge. كما أن عمليات الدفع والتحصيل والمحاسبة لا يجوز اعتبارها Offline قبل تحديد تسوية ledger آمنة.

لذلك الحالة الحالية هي **Phase A foundation — not production ready**. لا يجوز إنشاء GitHub Release نهائي أو إعلان جاهزية 100% قبل اجتياز بوابات الخطة في `docs/offline-first-execution-plan-2026-10-19.md`.

## تحقق الدفعة

- `git diff --check`: ناجح.
- `scripts/check-line-limits.py`: ناجح مع تحذيرات الملفات الكبيرة الموجودة مسبقًا.
- Flutter analyze/test/build الكاملان ينتظران تشغيل CI لأن Flutter غير مثبت في Sandbox الحالية.
- إعداد production signing وAPI لا يزال محميًا خلف GitHub Environment ولم يُستخدم أي مفتاح أو عنوان مخمّن.

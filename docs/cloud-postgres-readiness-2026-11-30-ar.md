# جاهزية قاعدة Render السحابية ومطابقة مخطط SQLite — 2026-11-30

## النتيجة التنفيذية

تم تأكيد وجود قاعدة Render مجانية صالحة للاستخدام المؤقت، وتم تأكيد أن نسخة الويب منشورة وتلتقط commits من `main` تلقائيًا. لم يتم بعد تحميل مخطط أعمال إلى Postgres، لأن التطبيق الحالي لا يملك طبقة PostgreSQL: الخادم يعتمد مباشرة على `node:sqlite` و`DatabaseSync`، وكل خدمات الأعمال تستقبل `DatabaseService` المبني على SQLite.

بناءً على طلب استخدام Render كحفظ نسخة سحابية ونسخة ويب، القرار الآمن الحالي هو:

- تبقى SQLite مصدر الحقيقة إلى أن يعتمد ترحيل مستقل ومختبر.
- تكون قاعدة Render هدف نسخة/استعادة سحابية مؤقتة، وليست قاعدة تشغيلية للتطبيق الآن.
- لا تُستخدم `DATABASE_URL` في الخادم قبل تنفيذ adapter ومخطط PostgreSQL واختبارات المطابقة.

## حالة Render المؤكدة

- مساحة العمل: `Alaber` — `tea-dc5556u1egvs73akaee0`
- قاعدة البيانات: `alaber-platform-db`
- Postgres: 17
- المعرف: `dpg-dc6o4jsipgvc73dimjv0-a`
- الخطة: `free`
- المنطقة: `oregon`
- الحالة: `available`
- تاريخ الانتهاء الظاهر: `2026-12-30T14:03:59.261823Z`
- IP allowlist: فارغة
- موقع الويب المنشور: `https://alaber-web.onrender.com`
- آخر نشر بعد توثيق Render: commit `68f0047ee6f61c8b7aa4537499a6d34cdd5c9146`، والحالة `live`

محاولة الاستعلام القراءة فقط من موصل Render محجوبة لأن IP allowlist فارغة. هذا لا يثبت أن القاعدة تحتوي مخططًا أو بيانات؛ لا يمكن إثبات ذلك قبل اتصال مسموح من خدمة Render أو موصل يعمل من شبكة مسموحة.

## مطابقة التقارير مع المصدر الحالي

التقارير التاريخية مفيدة لتحديد المخاطر، لكنها لا تمثل وحدها رأس `main` الحالي:

- `audit-database.md` فحص قديمًا 35 migration وسجل مخاطر حول `035_sync_transport`، وعزل الشركة في المزامنة، وحدود المعاملة، والتحقق من restore.
- `technical-inventory-and-final-readiness.md` يثبت أن SQLite كانت مصدر الحقيقة وأن backup/restore المحليين موجودان، لكنه يذكر Staging والجدولة والتخزين الخارجي كعناصر مفتوحة.
- `docs/INDEPENDENT-FINAL-READINESS-AUDIT-2026-11-27-ar.md` يذكر الحاجة إلى manifest موحد للترحيلات وربطه بالتشغيل والاستعادة.
- المصدر الحالي في `server/src/migrations/` يحتوي 83 ملفًا مرتبًا من `001_identity.ts` إلى `083_native_definition_reconciliation.ts`.
- `server/src/database.service.ts` يستخدم `DatabaseSync` و`SQLITE_DATABASE_PATH`، ولا توجد إشارة تشغيلية إلى `DATABASE_URL` أو عميل PostgreSQL في `server/package.json` أو `server/src`.
- `server/src/health.controller.ts` يعلن قاعدة `sqlite`، لذلك لا يجوز تشغيل الخادم على Postgres ثم إبقاء health contract كما هو.
- عدد من الوحدات يعتمد مباشرة على أنواع SQLite مثل `DatabaseSync` واستعلامات `sqlite_master` و`PRAGMA`؛ النقل ليس مجرد تغيير متغير بيئة.

## ما أُنجز من إعداد السحابة

1. تم حجز قاعدة Postgres المجانية والتحقق من حالتها وموعد انتهائها عبر موصل Render.
2. تم التحقق من نشر نسخة الويب على Render، ومن أن الدفع إلى `main` يطلق نشرًا تلقائيًا.
3. تم تثبيت قرار عدم اعتبار قاعدة فارغة نسخة احتياطية حتى يثبت إنشاء المخطط، النسخ، التحقق، والاستعادة.
4. تم تسجيل أن allowlist فارغة وأن الاستعلام الخارجي لا يمكن استخدامه لإثبات الجداول أو البيانات.

## ما تبقى قبل ربط SQLite بـ Render

### بوابة القرار

- اعتماد أن Render Postgres نسخة احتياطية فقط، مع بقاء SQLite مصدر الحقيقة، أو اعتماد ترحيل PostgreSQL لتصبح القاعدة السحابية مصدر التشغيل.
- تحديد ما إذا كانت النسخة تحتوي بيانات أعمال فعلية أم مخططًا فارغًا فقط. لا يجوز نسخ بيانات إنتاج أو بيانات مستخدم دون مسار backup/restore وموافقة واضحة.

### بوابة المخطط

- إنشاء migration manifest واحد مرتب لـ`001..083` مع checksum، بدل الاعتماد على أعداد التقارير التاريخية.
- تعريف DDL PostgreSQL مكافئ مع مراجعة الأنواع والفهارس والقيود و`company_id` وعزل الشركات.
- إعادة تصميم الأجزاء الخاصة بـSQLite: `PRAGMA`, `sqlite_master`, `json_extract`, `BEGIN IMMEDIATE`, `DatabaseSync`, وأنماط binding/return values.
- حل ملاحظات التدقيق القديمة الخاصة بـsync scope وtransactional outbox قبل اعتبار النقل آمنًا.
- إضافة اختبارات: قاعدة Postgres فارغة، تطبيق المخطط من الصفر، ترقية، backup/restore، tenant isolation، وقراءة `/v1/health` التي تعكس نوع القاعدة الفعلي.

### بوابة النقل والتشغيل

- إنشاء أداة تصدير SQLite إلى تنسيق محايد، ثم import إلى Postgres مع row counts وchecksums وforeign-key checks؛ لا يُستخدم dump SQL SQLite مباشرة.
- تشغيل restore drill في قاعدة Render منفصلة/مرحلية قبل أي بيانات حساسة.
- توفير اتصال داخلي من خدمة Render أو تشغيل أداة النقل من شبكة ذات IP مسموح؛ لا تُرسل كلمة مرور القاعدة إلى Git أو السجل.
- إنشاء Web Service للخادم فقط بعد أن يدعم Postgres، وضبط `HOST=0.0.0.0`, `PORT`, `AUTH_JWT_SECRET`, `CORS_ORIGINS` و`DATABASE_URL` من Environment في Render.
- ضبط Flutter على رابط Backend Render بعد نشره، لا على رابط Static Site.
- إضافة النطاق المخصص فقط بعد توفير اسم النطاق وتحديث DNS من المالك.

## الخلاصة

إعداد مورد Render السحابي والنسخة الحالية من الويب منجزان. أما «الوصول إلى مخطط SQLite وRender» فليس منجزًا بعد: المطلوب أولًا اعتماد نموذج النسخة الاحتياطية، ثم بناء طبقة ومخطط PostgreSQL متوافقين مع 83 migration الحالية، ثم إثبات backup/restore والعزل. لا ينبغي إنشاء خدمة Backend أو وضع `DATABASE_URL` في الخادم الحالي قبل هذه البوابات.

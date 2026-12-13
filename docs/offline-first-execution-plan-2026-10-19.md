# خطة تنفيذ Offline-first وخادمي الطرفيات ونسخة العميل

التاريخ: 2026-10-19

## القرار المعماري

سيصبح النظام ثلاث طبقات مترابطة، مع بقاء الخادم الحالي مصدر الحقيقة المركزي عند توفر الإنترنت:

1. **AlABER Edge Server**: نسخة Node/Nest الحالية تعمل على جهاز داخل الشبكة المحلية، وتستخدم SQLite الحالية بكل migrations. أجهزة الإدارة والطرفيات تتصل بها عبر LAN حتى عند انقطاع الإنترنت.
2. **تطبيق الإدارة/الطرفية Offline-first**: تطبيق Flutter كامل بقاعدة SQLite تشغيلية محلية، وطابور outbox للكتابات، وسجل مزامنة inbound/outbound، وسياسة تعارض صريحة لكل نوع بيانات.
3. **تطبيق العميل**: نكهة Flutter منفصلة compile-time لا تستورد أو تسجل مسارات الإدارة، وتحتوي على المتجر، الزائر، تسجيل العميل، السلة، العناوين، الطلبات، الدفع/الشحن المتاح، وحالة المزامنة الخاصة بالعميل فقط.

لن تُعامل قاعدة `cache_entries` الحالية كقاعدة أعمال؛ هي cache قراءة فقط وستبقى منفصلة عن قاعدة التشغيل.

## بروتوكول المزامنة

سيُضاف بروتوكول versioned لا يعتمد على تخمين الصفوف:

- `device_id`, `installation_id`, `dataset_id`, `cursor`, `schema_version`.
- `sync_operations`: عملية محلية ذات UUID، نوع المجال، payload، fingerprint، الحالة، عدد المحاولات، ووقت آخر محاولة.
- `sync_events`: أحداث append-only ذات sequence مركزي، entity type/id، operation، payload، actor، وسبب التغيير.
- `POST /v1/sync/push`: يقبل batch محدودًا، idempotency لكل operation، ويرد بالنتيجة أو تعارض قابل للحل.
- `GET /v1/sync/pull?cursor=...`: يعيد أحداثًا مرتبة مع cursor جديد، ولا يعيد بيانات خارج نطاق الجهاز.
- `POST /v1/sync/resolve`: يحفظ قرار حل التعارض كعملية مدققة.
- كل endpoint يفرض الشركة/المستودع/الدور والنطاق، ولا يسمح لجهاز العميل بسحب بيانات الإدارة.

## سياسة التعارض

- كتالوج ووصف وصور: last-write-wins مع `updated_at` وversion، مع حفظ conflict log.
- المخزون والقيود والمحاسبة والطلبات: لا يوجد silent last-write-wins؛ تُقبل كعمليات idempotent وتُرفض العملية المتعارضة مع سبب واضح.
- العناوين وسلة العميل: merge حسب UUID/line identity.
- الدفع والتحصيل وترحيل القيود: online-only ما لم يعتمد المجال صراحة ledger محليًا مع تسوية مدققة.
- كل عملية مرفوضة تبقى قابلة لإعادة المحاولة أو الحل، ولا تُحذف من outbox.

## مراحل التنفيذ وقوابِل القبول

### المرحلة A — أساس التخزين والمزامنة

- فصل `cache_entries` عن جداول التشغيل.
- إضافة migrations محلية لجداول الهوية، الشركات، المستودعات، العملات، التصنيفات، المنتجات، الأسعار، المخزون، السلة، العناوين، الطلبات، وoutbox/sync metadata.
- إضافة transaction boundary وforeign keys وschema version.
- اختبارات restart، crash recovery، duplicate operation، وcorrupt payload.

**بوابة القبول:** يمكن إيقاف التطبيق أثناء الكتابة وإعادة تشغيله دون فقد عملية أو تكرارها.

### المرحلة B — Edge Server وSync API

- إضافة sync module إلى الخادم.
- إضافة event recording داخل الخدمات التي تغيّر البيانات، لا في controller فقط.
- push/pull/resolve مع authorization وidempotency وrate limits.
- إضافة إعداد LAN binding، health endpoint، وbackup/restore للـEdge SQLite.

**بوابة القبول:** جهازان على LAN ينفذان تغييرات متوافقة، وجهاز ثالث يعاد تشغيله ويكمل من cursor صحيح.

### المرحلة C — Flutter Offline-first للإدارة والطرفيات

- repository يقرأ محليًا أولًا ويكتب transaction محلية.
- SyncEngine يعمل عند فتح التطبيق، وعند عودة الاتصال، وبزر يدوي.
- شارة Online/Offline وpending/conflict/error لكل عملية.
- منع العمليات التي لا يمكن تسويتها بأمان بدل إعطاء نجاح كاذب.
- توصيل جميع الشاشات الحالية بالمخزن المحلي تدريجيًا.

**بوابة القبول:** الكتالوج والمخزون والطلبات المسموح بها تعمل دون إنترنت، ثم تتزامن بلا duplicate عند عودته.

### المرحلة D — نكهة تطبيق العميل

- `customer` flavor/entrypoint منفصل.
- قائمة routes allow-list للعميل فقط.
- إزالة استيرادات الإدارة من build العميل، لا مجرد إخفاء الأزرار.
- قاعدة عميل محدودة النطاق، session للعميل/الزائر، سلة، عناوين، طلبات، sync status.
- اختبار route audit يتأكد أن `/admin/*` غير موجود في customer artifact.

**بوابة القبول:** APK العميل لا يحتوي routes أو imports الإدارة، ويستطيع الزائر/العميل تصفح الكتالوج والسلة والطلب حسب السياسة.

### المرحلة E — بناء وإصدار

- `admin-edge` و`customer` artifacts منفصلة.
- build matrix للـARM64 وARMv7 وx86_64.
- signing عبر GitHub Environment production فقط.
- smoke tests على Edge LAN، online central، offline، reconnect، conflict، backup/restore.
- GitHub Release لا يُنشأ إلا بعد نجاح كل البوابات ووجود API/signing configuration.

## حالة المستودع الحالية

- Flutter يملك SQLite لجدول `cache_entries` فقط؛ ليست قاعدة تشغيل Offline.
- لا يوجد `SyncEngine` أو `outbox` أو sync API في الخادم.
- الخادم لديه 34 migration ومجالات أعمال كثيرة، ويمتلك idempotency في عمليات متعددة، وهذا يُعاد استخدامه.
- التطبيق الحالي يحتوي مسارات الإدارة والعميل في artifact واحد.
- بناء Demo السابق أزيل، وبوابة تسجيل الدخول الحقيقية مفعلة.
- لا توجد حاليًا بيئة production ومفاتيح Android الإنتاجية القابلة للتحقق في GitHub.

## معيار إعلان الجاهزية

لن يُكتب «جاهز 100%» إلا إذا أرفق التقرير:

1. نتيجة migrations المحلية والمركزية.
2. نتيجة اختبارات push/pull/conflict/idempotency/restart.
3. نتيجة اختبار انقطاع الإنترنت أثناء كل عملية مدعومة.
4. نتيجة route audit لتطبيق العميل.
5. نتيجة backup/restore للـEdge.
6. SHA-256 وsigning certificate لكل APK.
7. رابط GitHub Release وبيانات API/Environment المستخدمة دون كشف الأسرار.

هذه الخطة قابلة للتنفيذ، لكنها ليست ادعاءً بأن المستودع الحالي يحققها الآن؛ التنفيذ الكامل يتطلب إكمال المراحل والبوابات أعلاه.

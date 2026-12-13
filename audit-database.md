# تقرير تدقيق قاعدة البيانات والهجرات

**المستودع:** `/home/ubuntu/audit-project`  
**النطاق:** SQLite، طبقة البيانات، المخطط والقيود والفهارس، المعاملات، الهجرات، النسخ الاحتياطي والاستعادة، وعزل الشركات.  
**تاريخ الفحص:** 2026-10-19  
**الحكم:** **FAIL**  
**الدرجة:** **5.5/10**

## ملخص تنفيذي

طبقة SQLite ليست بدائية: يوجد مسار هجرات مركزي مع checksums ومعاملة لكل migration، تفعيل `foreign_keys` و`busy_timeout`، قيود مركبة جيدة في المخزون والشحن، ونسخ احتياطي باستخدام `VACUUM INTO` مع تحقق integrity وforeign keys، واستعادة مرحلية ذرية وملفات خاصة. لكن لا أوصي بالإطلاق حالياً للأسباب التالية:

1. **الاختبارات لا تمر:** `npm test` انتهى بـ `exit=1`، ونجح 93 من 102 وفشل 9؛ السبب المتكرر المثبت هو أن المخطط يطبق migration رقم 035 بينما الاختبارات تتوقع 34.
2. **مخطط النقل/المزامنة لا يفرض عزل الشركة في قاعدة البيانات:** `sync_events` لا يحتوي `company_id` ولا FK للمستخدم/الشركة، والتصفية تعتمد على `json_extract(payload_json,'$.companyId')`. هذا يترك سلامة العزل معتمدة على طبقة التطبيق/شكل payload وليس على قيد علائقي.
3. **عملية المزامنة غير ذرية عبر المجال وسجل المزامنة:** التغيير التجاري ينفذ قبل فتح معاملة إدخال `sync_events` و`sync_push_idempotency`. فشل الجزء الثاني قد يترك تغييراً تجارياً ناجحاً بلا حدث مزامنة.
4. **الاستعادة تتحقق من شكل سجل الهجرات لا من مطابقته للمخطط الحالي:** وجود IDs وchecksums بصيغة صحيحة لا يثبت أن مجموعة الهجرات كاملة أو أن checksums مطابقة للكود الحالي.

لا يوجد دليل على P0 مؤكّد (تلف بيانات حالي أو تسريب عابر للشركات ثبت عبر اختبار نهاية إلى نهاية)، لكن وجود فجوات P1 أعلاه، مع فشل بوابة الاختبارات، يجعل البوابة **FAIL**.

## منهج الفحص والأوامر

- جرد الملفات المصدرية والهجرات: `find server/src -maxdepth 2 -type f | sort`؛ عُثر على 35 migration من `001_identity` حتى `035_sync_transport`.
- فحص ثابت للكود: `grep` على `transaction|BEGIN|COMMIT|ROLLBACK|company_id|foreign_keys|backup|restore`، وقراءة الملفات مع `nl -ba` لتثبيت أرقام الأسطر.
- اختبار الخادم: من `server/` تم تشغيل `npm test`؛ النتيجة المثبتة في المخرجات: `# tests 102`, `# pass 93`, `# fail 9`, `exit=1`.
- تحقق عملي من المخطط: تهيئة `DatabaseService` على SQLite مؤقتة ثم قراءة `PRAGMA table_info`, `PRAGMA foreign_key_list`, و`PRAGMA index_list` للجداول الحساسة.
- لم أعدّل كود الإنتاج. تم إنشاء هذا التقرير فقط في المسار المطلوب.

## النتائج التفصيلية

### DB-01 — فشل بوابة الاختبارات بعد إضافة migration 035 — P1 — مثبت

**الأثر:** CI/بوابة الإصدار غير خضراء، ولا يوجد دليل آلي موثوق أن مسار الهجرة والنسخ/الاستعادة متسق مع المخطط الحالي.

**الأدلة:**

- `server/src/database.service.ts:78` يسجل `syncTransportMigration`، و`server/src/database.service.ts:104-123` يطبق كل migration ويخزن checksum.
- `server/src/migrations/035_sync_transport.ts:1-30` ينشئ ثلاث جداول جديدة.
- تشغيل `npm test` أعطى `93 pass / 9 fail`.
- `server/test/database.test.mjs:19` يتوقع `34` لكن الفعلي `35`.
- `server/test/database.test.mjs:50-53` يتوقع قائمة تنتهي بـ `034_manual_shipments` لكن الفعلي يضيف `035_sync_transport`.
- `server/test/backup.test.mjs:24` و`server/test/backup-retain.test.mjs:61` و`server/test/restore.test.mjs:67,98,133` تفشل برسالة `Expected values to be strictly equal: 35 !== 34`.

**الحالة:** مثبتة مباشرة بإعادة التشغيل. قد يكون الإصلاح المقصود تحديث الاختبارات، لكن لا يجوز اعتبار ذلك نجاحاً قبل تحديث assertions وإضافة اختبارات migration 035 الخاصة بها ثم إعادة تشغيل المجموعة كاملة.

### DB-02 — عزل الشركة غير ممثل بقيد علائقي في جداول المزامنة — P1 — محتمل/خطر تصميمي مثبت جزئياً

**الأثر:** صفوف `sync_events` يمكن أن تُكتب بلا `company_id` أو FK يثبت ملكية الحدث. الاستعلام في طبقة التطبيق يستنتج الشركة من JSON، ما يجعل العزل حساساً لتغير payload أو إضافة نوع كيان جديد. كما أن `sync_push_idempotency` و`sync_conflict_resolutions` لا تفرضان وجود المستخدم في `users` ولا عضويته في الشركة.

**الأدلة:**

- `server/src/migrations/035_sync_transport.ts:2-15`: `sync_events` يحتوي `actor_user_id` و`entity_id` و`payload_json`، لكنه لا يحتوي `company_id` ولا أي `REFERENCES`؛ الفهارس هي sequence و(entity_type, entity_id, version) فقط.
- `server/src/migrations/035_sync_transport.ts:16-30`: جداول idempotency/conflict تحتوي `user_id` فقط بلا FK إلى `users` أو `user_company_access`.
- `server/src/sync/sync.service.ts:92-99`: `pull` يرشح بـ `actor_user_id=? OR json_extract(payload_json,'$.companyId') IN (...)`، وليس بمفتاح شركة علائقي.
- تحقق SQLite العملي أظهر أن `PRAGMA foreign_key_list(sync_events)` و`...sync_push_idempotency` و`...sync_conflict_resolutions` لا تعيد قيود FK، بخلاف `shipments` التي أعادت FK مركباً إلى `orders(company_id,id)`.
- `server/src/sync/sync-domain-applier.ts:15-18` يقرأ `companyId` من payload ويترك ضمانه لخدمات المجال؛ هذا يقلل الخطر الحالي لكنه لا يعوض قيد قاعدة البيانات.

**الحالة:** لم أثبت تسريباً فعلياً عبر endpoint في هذا الفحص، لذلك التصنيف ليس P0 مثبتاً. لكنه خطر عزل متعدد الشركات مرتفع، ويمكن أن يظهر مع كاتب SQL آخر أو نوع sync جديد أو payload لا يحمل `companyId`.

### DB-03 — حدود المعاملة لا تغطي التغيير التجاري وحدث المزامنة معاً — P1 — مثبت تصميمياً، سيناريو الفشل محتمل

**الأثر:** يمكن أن ينجح domain write ثم يفشل إدخال حدث المزامنة/سجل idempotency؛ عندها تصبح قاعدة المجال متغيرة لكن الأجهزة لن ترى حدثاً قابلاً للسحب، أو تعود الاستجابة بخطأ مع بقاء التغيير التجاري.

**الأدلة:**

- `server/src/sync/sync.service.ts:47-50` يصرح أن خدمات المجال تملك المعاملة، ثم يستدعي `this.domains.apply(...)` قبل فتح معاملة النقل.
- `server/src/sync/sync.service.ts:61-82` يفتح `BEGIN IMMEDIATE` فقط لإدخال `sync_events` و`sync_push_idempotency` ثم يعمل `ROLLBACK` عند الخطأ.
- لا توجد معاملة خارجية مشتركة تشمل `domains.apply` وكتابة الحدث. لذلك `ROLLBACK` في الأسطر 80-82 لا يستطيع التراجع عن معاملة المجال المنفصلة.

**الحالة:** مثبت من ترتيب التنفيذ؛ لم أقم بإحداث فشل إنتاجي متعمد. يلزم اختبار fault injection يسبب فشل إدخال sync بعد نجاح domain transaction لإثبات النتيجة التشغيلية، لكن التصميم الحالي لا يحقق atomicity.

### DB-04 — تحقق الاستعادة لا يثبت تطابق المخطط مع النسخة الحالية — P2 — مثبت

**الأثر:** يمكن قبول ملف SQLite يحتوي `schema_migrations` غير فارغاً، وIDs مطابقة regex وchecksums بطول 64 hex، رغم أن migration مفقودة أو checksum غير مطابق للكود الحالي. قد ينتج عن ذلك استعادة ملف غير متوافق مع binary الحالي.

**الأدلة:**

- `server/scripts/restore-sqlite.mjs:103-116` ينفذ `integrity_check` و`foreign_key_check` ثم يقرأ سجل الهجرات.
- الشرط في `server/scripts/restore-sqlite.mjs:112-115` يتحقق فقط من `migrations.length !== 0` وregex للـ ID والـ checksum؛ لا يقارن القائمة بـ `MIGRATIONS` ولا يعيد حساب SHA-256 من SQL الحالي.
- في المقابل، الإقلاع العادي في `server/src/database.service.ts:104-111` يعيد حساب checksum ويطرح خطأ عند `Applied migration changed`، ما يبين أن restore أضعف من مسار التشغيل.

**الحالة:** مثبتة بقراءة الكود. لم أعدّل نسخة backup فعلية.

### DB-05 — قبول استعادة AES-CBC قديم غير موثق كسياسة — P2 — مثبت السلوك، قابل للتحقق كسياسة فقط

**الأثر:** الاستعادة تسمح format قديم غير موثق/غير authenticated بعد opt-in، ما يضع سلامة النسخة على provenance خارجي بدلاً من التحقق التشفيري.

**الأدلة:**

- `server/scripts/restore-sqlite.mjs:150` يطبع تحذيراً بأن legacy AES-CBC لا يملك authenticated encryption.
- اختبارات `server/test/restore.test.mjs:111-133` تغطي أن هذا يتطلب opt-in، لكنها لا تثبت وجود سياسة تشغيل تمنع استخدامه في الإنتاج.
- التشفير الحديث AES-GCM موجود في `server/scripts/backup-crypto.mjs:127-145`، وهذا جانب إيجابي.

**الحالة:** مثبت أن المسار موجود ومحمِي بـ opt-in؛ غير قابل للتحقق من هذا المستودع إن كانت سياسة النشر تمنع legacy فعلياً. يجب حسم القرار صراحة: منع legacy في الإنتاج أو توثيق قبول المخاطر.

### DB-06 — لا توجد قيود/فهارس شركة مباشرة لمسار sync مع اعتماد على JSON — P2 — مثبت

**الأثر:** حتى إن كان العزل صحيحاً وظيفياً اليوم، فإن `json_extract` على payload ليس بديلاً عن عمود مفهرس؛ قد يسبب كلفة قراءة متزايدة مع نمو event log ويصعّب فحص سلامة البيانات.

**الأدلة:**

- `server/src/sync/sync.service.ts:92-99` يستخدم `json_extract(payload_json,'$.companyId')` في filter.
- `server/src/migrations/035_sync_transport.ts:14-15` لا يحتوي فهرساً على `company_id` (لأنه غير موجود)، ولا expression index على companyId.

**الحالة:** مثبتة من المخطط والاستعلام. أثر الأداء الفعلي عند حجم الإنتاج غير قابل للتحقق دون بيانات/خطة تشغيلية.

## الجوانب الجيدة المثبتة

- `server/src/database.service.ts:91-93` يفتح SQLite مع `PRAGMA foreign_keys = ON` و`busy_timeout = 5000`.
- `server/src/database.service.ts:113-122` يطبق كل migration داخل `BEGIN IMMEDIATE` ويسجل checksum بعد نجاح SQL، مع rollback عند الخطأ.
- `server/src/migrations/010_warehouse_inventory.ts:18-57` يفرض FK مركباً للمخزون إلى `warehouses(company_id,id)`، uniqueness/idempotency، وimmutability triggers لحركات المخزون.
- `server/src/migrations/034_manual_shipments.ts:2-25` يفرض FK مركباً للشحنة إلى `orders(company_id,id)` وفهارس company/status، وهو نمط ينبغي إعادة استخدامه في sync.
- `server/scripts/backup-sqlite.mjs:39-70` يتحقق من integrity وforeign keys، يستخدم `VACUUM INTO`، ينشر الملف عبر hard link بعد fsync، ويضبط mode 0600.
- `server/scripts/restore-sqlite.mjs:122-153` يستخدم staging directory خاصاً، يتحقق قبل النشر، ويرفض destination موجوداً، مع تنظيف residue؛ اختبارات الرفض المرتبطة بذلك نجحت.
- الاختبارات أظهرت نجاح checks أساسية للعلاقات وعزل المخزون/الشحن، رغم فشل assertions القديمة الخاصة بعدد الهجرات.

## خطة الإغلاق التنفيذية المرتبة

1. **P1 — إصلاح بوابة الاختبارات قبل أي release:** تحديث expected migration list/count إلى 35، إضافة assertions لمخطط `035_sync_transport`، ثم تشغيل `npm test` حتى `102/102` (أو العدد الجديد) بلا failures. لا تكتفِ بتغيير الأرقام؛ راجع سبب فشل `api.test.mjs` و`company-scoped-api.test.mjs` بعد تحديث baseline.
2. **P1 — إعادة تصميم sync ليكون company-scoped علائقياً:** إضافة `company_id NOT NULL REFERENCES companies(id)` إلى `sync_events`، وFK مركب/تحقق عضوية مناسب لـ `(actor_user_id,company_id)`، وإضافة company scope إلى idempotency/conflict tables. اجعل `UNIQUE(company_id,entity_type,entity_id,version)` أو ما يلزم حسب semantics، وفهرس `(company_id,sequence)` و`(company_id,entity_type,entity_id,version)`. اكتب migration forward-only مع backfill/رفض آمن للصفوف القديمة.
3. **P1 — توحيد transaction boundary:** إمّا تمرير transaction handle واحد إلى domain services وsync writer، أو اعتماد transactional outbox داخل نفس معاملة المجال ثم نشر الأحداث من worker idempotent. أضف اختبار فشل بعد domain write وقبل event insert، واختبار retry/concurrent duplicate.
4. **P1/P2 — اختبارات عزل عدائية:** أضف حالات مستخدم في شركة A يسحب/يدفع event لشركة B، payload بلا companyId، entityId متصادم بين شركتين، مستخدم محذوف، وdirect SQL insert. يجب أن تفشل كل الحالات بقيد DB أو authorization واضح، لا بمجرد convention.
5. **P2 — تقوية restore validation:** شارك قائمة الهجرات/checksum من مصدر واحد مع runtime، وتحقق من exact ordered set، وSHA-256 الفعلي لكل migration. ارفض migration إضافية/ناقصة/معاد ترتيبها قبل نشر الملف. أضف اختبار backup tampered schema history.
6. **P2 — قرار تشغيلي للتشفير:** امنع legacy AES-CBC افتراضياً في build الإنتاجي، أو وثّق opt-in وصلاحية provenance ومدة التخلص منه. أضف اختباراً يثبت أن pipeline الإنتاج لا يقبل legacy إن كان هذا هو القرار.
7. **P2 — اختبار استمرارية قابل للإثبات:** نفذ restore دوري من artifact مشفر إلى بيئة معزولة، ثم شغّل `PRAGMA integrity_check`, `foreign_key_check`, migration compatibility، smoke queries، وسجّل RPO/RTO ونتيجة drill. لا يوجد في الملفات التي فُحصت دليل على جدولة/مراقبة هذا التشغيل؛ اعتبرها نقطة تشغيلية غير قابلة للتحقق حتى يضاف دليل.
8. **P3 — مراقبة وصيانة:** راقب حجم `sync_events`، latency للـ pull، ونتائج backup/restore؛ أضف retention/archival للأحداث مع الحفاظ على cursor semantics، واستخدم `EXPLAIN QUERY PLAN` بعد إدخال company indexes.

## مصفوفة الحكم

| المعرّف | الموضوع | التصنيف | الحالة | أثر البوابة |
|---|---|---:|---|---|
| DB-01 | 9 اختبارات فاشلة بعد migration 035 | P1 | مثبت | مانع حتى الإصلاح |
| DB-02 | عزل sync غير ممثل في schema | P1 | محتمل/مثبت جزئياً | مانع حتى إثبات/تقوية الحدود |
| DB-03 | atomicity منفصلة بين domain وsync | P1 | مثبت تصميمياً | مانع حتى outbox/transaction موحدة |
| DB-04 | restore لا يطابق checksums الحالية | P2 | مثبت | عالي الأهمية |
| DB-05 | legacy AES-CBC | P2 | سلوك مثبت، السياسة غير قابلة للتحقق | قرار تشغيلي مطلوب |
| DB-06 | JSON scope بلا company index/FK | P2 | مثبت | أداء وقابلية تدقيق |

**النتيجة النهائية:** **FAIL — لا تطلق قبل إغلاق DB-01 وDB-02 وDB-03، ثم إعادة تشغيل الاختبارات والتحقق من restore/tenant isolation.**

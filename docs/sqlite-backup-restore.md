# نسخ SQLite واستعادتها بأمان

هذه إجراءات محلية/تشغيلية لاستعادة نسخة **إلى مسار جديد**. لا تستبدل قاعدة تشغيل ولا تحوّل حركة المرور تلقائياً. لا تضع النسخ أو مفاتيحها أو بيانات العملاء في Git.

## تنسيق التشفير

النسخ المشفرة الجديدة باستخدام `npm run db:backup:retain` تستخدم AES-256-GCM مع اشتقاق مفتاح scrypt (salt عشوائي)، وnonce/tag مستقلين، وتوثّق الترويسة. أي تعديل في ciphertext أو المفتاح يفشل مغلقاً عند التحقق من authentication tag. يظل الامتداد `.sqlite.enc` للتوافق مع المسارات الحالية.

نسخ AES-256-CBC/PBKDF2 القديمة غير موثّقة تشفيرياً؛ لذلك ترفضها الاستعادة افتراضياً. بعد التحقق من مصدر النسخة خارجياً فقط، يمكن اختيارها صراحةً بخيار `--allow-legacy-cbc` (أو `ALLOW_LEGACY_CBC_RESTORE=1`)؛ ينتج التحذير و`legacyFormat: true`. لا يُنشئ النظام نسخ CBC جديدة ولا يثبت الخيار أصالة النسخة.

## إنشاء نسخة

من مجلد `server`:

```bash
npm run db:backup -- /absolute/path/live.sqlite /secure/backup/alaber.sqlite
```

نسخة مشفرة مع احتفاظ:

```bash
install -d -m 700 /secure/backup
SQLITE_DATABASE_PATH=/absolute/path/live.sqlite \
BACKUP_OUTPUT_DIR=/secure/backup \
BACKUP_ENCRYPTION_KEY_FILE=/secure/keys/alaber-backup.secret \
BACKUP_RETENTION_DAYS=30 \
npm run db:backup:retain
```

`BACKUP_OUTPUT_DIR` يجب أن يكون دليلاً حقيقياً مملوكاً للمستخدم المشغّل وغير متاح للمجموعة/الآخرين (0700)، ولا يقبل المسارات التي تمر عبر symlink أو آباءً قابلين للكتابة من الآخرين دون sticky bit. أداة النسخ تعطي كل artifact اسماً عشوائياً فريداً، وترفض وجهة موجودة بدلاً من حذفها، وتنشر snapshot بعد الفحص ذرياً. أداة retention لا تتبع symlink عند تنظيف الملفات القديمة.

ملف المفتاح يجب أن يكون ملفاً عادياً بصلاحية تمنع وصول المجموعة والآخرين (عادة `0600`) وامتداده `.key` أو `.secret`. استخدم مخزن أسرار/نسخ مفاتيح منفصلاً عن النسخة نفسها. فقدان المفتاح يعني عدم القدرة على فك النسخة. الأداة لا تهيئ scheduler ولا تخزن مفاتيح.

## استعادة نسخة plaintext

```bash
install -d -m 700 /secure/recovery
npm run db:restore -- \
  /secure/backup/alaber.sqlite \
  /secure/recovery/alaber-restored.sqlite
```

## استعادة نسخة AES-GCM المشفرة

```bash
npm run db:restore -- \
  /secure/backup/alaber.sqlite.enc \
  /secure/recovery/alaber-restored.sqlite \
  /secure/keys/alaber-backup.secret
```

## استعادة نسخة CBC قديمة — موافقة صريحة فقط

```bash
npm run db:restore -- \
  /secure/legacy/alaber.sqlite.enc \
  /secure/recovery/alaber-legacy-restored.sqlite \
  /secure/keys/alaber-backup.secret \
  --allow-legacy-cbc
```

الأداة ترفض المصدر/الهدف المتطابق، والهدف الموجود (بما فيه symlink مكسور)، ووجود `-wal`/`-shm` على الهدف، ومفتاحاً مكشوف الصلاحية. مجلد الوجهة نفسه يجب أن يكون دليلاً فعلياً بلا أي مكوّن symlink، مملوكاً للمستخدم وبلا وصول للمجموعة/الآخرين (لذلك استخدم `0700` كما في المثال)؛ كما ترفض الآباء القابلين للكتابة من الآخرين دون sticky bit قبل إنشاء أي مجلد. تُرفض الوجهات العامة قبل إنشاء أي staging. تُجهز النسخة في مجلد خاص مؤقتاً، وتتحقق من `PRAGMA integrity_check` و`foreign_key_check` وسجل ترحيلات AlABER، وتحدد الصلاحيات `0600`، ثم تنشر الملف بالربط الذري الذي يرفض الاستبدال. عند فشل فحص GCM/SQLite أو المفتاح تنظّف البيانات المؤقتة ولا ينشأ هدف جزئي.

الناتج JSON يبين مسار الهدف، عدد الترحيلات، مخالفات FK (يجب أن تكون صفراً)، `mode`، حالة التشفير و`legacyFormat`. لا يطبع محتوى المفتاح. الاستعادة لا تشغّل API ولا تغيّر `SQLITE_DATABASE_PATH` ولا تضيف أو تحذف سجلات أعمال.

## تحقق/تمرين استعادة

- نفّذ الاستعادة إلى مسار جديد خارج مجلد قاعدة الإنتاج، وراجع نتيجة JSON.
- في بيئة معزولة فقط، شغّل الخادم على النسخة المستعادة مع `SQLITE_DATABASE_PATH=/absolute/recovery/alaber-restored.sqlite` ومنفذ منفصل، ثم افحص `/v1/health` واختبر القراءة المطلوبة. ستطبق الخدمة migrations لاحقة عند فتحها؛ لا توجهها إلى المصدر الحي خلال تمرين الاستعادة.
- قارن رقم الإصدار/نقطة النسخ المتوقعة مع سجل التشغيل. اختبار integrity لا يضمن أن بيانات المصدر حديثة أو أنها نقطة استعادة الأعمال الصحيحة.
- أي تحويل قاعدة قائمة إلى المستعادة أو cutover أو استبدال DB نشطة خطوة تشغيلية مدمرة تحتاج توقف الخدمة، نسخة قبل التبديل، موافقة مالك، وخطة rollback؛ هذه الأداة لا تنفذها.

## حدود تشغيل الأدوات المحلية

`dev-up/down/status` لا تدير إلا Linux الذي يدعم `/proc`, `ss`, `flock` و`pidfd`. مطابقة API/Flutter تتحقق من executable وargv ومجلد المشروع وstart-time؛ PID files مكتوبة ذرياً، والأداة ترفض تبني خدمة مستجيبة غير مملوكة. فشل أو غياب `ss` يعني تعذر التحقق، ولا يعامل كمنفذ خالٍ. في بيئة لا توفر pidfd لا ترسل الأداة signal تلقائياً. إذا بقي descendant/listener بعد مهلة الإيقاف، تحفظ الأداة السجل وتطلب فحصاً يدوياً بدلاً من إعلان النجاح.

## ما بقي تشغيلياً

التشفير والاحتفاظ واختبارات restore الآلية لا تثبت النسخ خارج الجهاز، scheduler والتنبيهات، إدارة/تدوير/استعادة مفاتيح KMS، restore drill على Staging، RPO/RTO، مراقبة امتلاء القرص، أو إجراء cutover/rollback مع مالك الأعمال. لا تُعلن DR أو جاهزية إنتاج قبل إغلاق هذه البنود ببيئة المالك.

# تقرير المرحلة 1 — التشغيل المحلي وقاعدة البيانات — 2026-10-17

## الحالة وحدود الادعاء

نُشرت المرحلة 1 بالالتزام `53da249a37a53eb6617b80c04cb18f8558f626a3` على `origin/main`. نجح Quality run `39063035436` وFlutter Build run `39063075047` على SHA نفسه؛ تفاصيلها وروابطها في قسم نتائج GitHub أدناه. لم تتغير شاشات المنتج أو migrations أو سياسة Offline/البيع، ولم تُضف بيانات أعمال إلى قاعدة المعاينة.

هذا تقرير تنفيذ واختبار لهذه المرحلة، وليس شهادة إطلاق إنتاجي أو اختبار اختراق كامل. أجرى مراجعون مستقلون مراجعة ساكنة read-only؛ عالجت الموانع التي كشفوها، ثم أكدوا عدم بقاء مانع Critical/High ضمن الملفات التي راجعوها. لا تغني المراجعة الساكنة عن Pentest أو Staging أو اختبار جهاز.

## جرد ما قبل التنفيذ من المصدر

- `server/src/database.service.ts` هو مصدر SQLite المركزي؛ migrations مرقمة 001–032 مع checksum وفحوص FK. Flutter `LocalDatabase` cache وصفي للكتالوج فقط، بلا أسعار/مخزون أو طلبات Offline رسمية. بقي هذا العقد كما هو.
- `backup-sqlite.mjs` كان ينشئ snapshot بـ`VACUUM INTO` ويتحقق من سلامة SQLite/FK، و`backup-retain.mjs` كان يدعم نسخاً مشفرة، لكن لم توجد أداة restore تشغيلية. تنسيق CBC التاريخي غير موثّق تشفيرياً.
- `dev-up/down/status` كانت موجودة لكن لم تثبت هوية PID/مالك المنفذ بما يكفي، وكان فشل فحص المنفذ قابلاً للالتباس مع خلوه؛ بدء الخدمة ثم تعثر تسجيل PID قد يتركها حية.

## ما أُنجز

### نسخ SQLite واستعادتها

- أضيف `npm run db:restore -- <backup.sqlite[.enc]> <new-database-path> [key-file.key] [--allow-legacy-cbc]`. الاستعادة ترفض هدفاً موجوداً، والمصدر نفسه كهدف، وsidecars (`-wal`/`-shm`)، ومساراً يمر عبر symlink. تُثبت سلامة قاعدة البيانات وforeign keys وسجل migrations/checksums، ثم تحدد الملف النهائي `0600` وتنشره ذرياً بلا استبدال.
- أضيف `server/scripts/private-directory.mjs` كسياسة مشتركة لمسارات النسخ والتشفير والاستعادة: يجب أن يكون دليل الوجهة النهائي حقيقياً ومملوكاً للمستخدم وبصلاحية خاصة `0700`، وترفض مكونات symlink والآباء القابلة للكتابة من المجموعة/الآخرين من دون sticky bit. تُفحص الآباء قبل الإنشاء، فلا ينشأ دليل مرحلي داخل مسار غير موثوق. مجلدات staging خاصة وتُنظف عند الفشل.
- تحسين `backup-sqlite.mjs` ينشئ snapshot في staging خاص، ويتحقق من السلامة قبل النشر، ويرفض تعارض اسم الوجهة ولا يحذف ملفاً سابقاً؛ المصدر read-only. لا تتغير قاعدة الأعمال أثناء النسخ أو الاستعادة.
- أصبحت النسخ المشفرة **الجديدة** AES-256-GCM مع salt/nonce عشوائيين وscrypt وtag وترويسة موثقة، بتدفق streaming. مفاتيح وملفات المصدر تُفتح وتُتحقق دون اتباع symlink، وتُقارن هوية الملف/بياناته قبل وبعد القراءة. لا تُنشأ نسخ CBC جديدة.
- بقي فك نسخ AES-256-CBC/PBKDF2 التاريخية للتوافق، لكنه **مرفوض افتراضياً** ويحتاج موافقة صريحة `--allow-legacy-cbc` أو `ALLOW_LEGACY_CBC_RESTORE=1` بعد تحقق خارجي من مصدر النسخة. هذا التفعيل لا يثبت أصالة النسخة القديمة.
- حُدث [دليل SQLite للنسخ والاستعادة](sqlite-backup-restore.md)، بما يشمل أوامر التشغيل الآمن، شرط الدليل الخاص، سياسة CBC، والقيود. لا تنفذ الأداة cutover أو تبديل قاعدة إنتاج.

### سلامة التشغيل المحلي

- يثبت `dev-process.sh` العملية عبر executable وargv ومجلد العمل ووقت البدء، وتُرسل الإشارات عبر `pidfd` بعد إعادة التحقق. كتابة PID ذرية وبلا استبدال، وحذفه مشروط بتطابق الهوية.
- صار فحص المنافذ ثلاثي الحالة: listener، خالٍ بعد استعلام `ss` ناجح، أو تعذر التحقق. غياب/فشل `ss` **لا** يعادل منفذاً خالياً؛ يحفظ `dev-up/down` سجل PID ويرفض إغلاقاً ناجحاً عند تعذر التحقق.
- لا يتبنى `dev-up` listener مجهولاً. كما يتحقق من خلو المنفذ قبل حذف سجل PID متقادم؛ إذا بقي listener أو تعذر `ss` يحفظ السجل. `dev-down` لا يعلن الإغلاق إذا بقي listener بعد مهلة محددة.
- أضيف/حُدث `scripts/test-dev-process.sh` لاختبار رفض PID غير تابع، رفض API/Web lookalikes، الإيقاف الآمن للعملية الفعلية، ورفض نتيجة `ss` الفاشلة. cleanup في الاختبار يستخدم `pidfd` مع مطابقة start-time بدلاً من إرسال `kill` عشوائي.

## نتائج التحقق المحلي على آخر تعديل

- `cd server && npm run lint`: نجاح.
- `cd server && npm test`: **87/87 ناجحة، 0 فشل، 0 تخطٍ**.
- اختبارات النسخ والاستعادة المستهدفة (`backup.test.mjs`, `backup-retain.test.mjs`, `restore.test.mjs`): **10/10 ناجحة**؛ تشمل رفض وجهة عامة، ورفض symlink، ورفض أب group/world-writable بلا sticky، وحفظ الهدف الموجود، وفحص restore/plaintext/GCM/CBC.
- `bash scripts/test-dev-process.sh`: نجاح؛ فحوص Bash/Python/Node syntax، `scripts/check-line-limits.py` و`git diff --check` نجحت.
- اختبار حي: رفض Web غير مملوكة دون قتلها وتنظيف API التي بدأها `dev-up`؛ ثم دورة `dev-up/status/down` أثبتت API health وWeb HTTP 200 وملكية PID، وأوقفت الخدمتين. لم يبق listener أو PID file.
- اختبار حي إضافي: عند وجود سجل Web متقادم ومنفذ 5173 يستمع عليه Web غير مملوك، رفض `dev-up` المتابعة وحفظ السجل، وترك Web الأجنبي كما هو، وأوقف API التي بدأها بنفسه. أزيل سجل الاختبار بعد تحقق تطابق قيمته.

## نتائج GitHub على SHA المنشور

- نجح Quality [`39063035436`](https://github.com/goodlooking3/AlABER-and-15.10.20206-2026-10-17/actions/runs/39063035436) على `53da249a37a53eb6617b80c04cb18f8558f626a3`؛ اجتاز type-check وبناء/اختبارات الخادم وحارس الملفات واختبار حماية ملكية العمليات.
- لا يشغّل Flutter Build نفسه تلقائياً إلا عند تغييرات `app/**` أو ملف workflow؛ ولأن المرحلة 1 لم تغيّر Flutter، شُغّل يدوياً على SHA نفسه. نجح Analyze وFlutter Test وBuild Web وBuild Android APKs في [`39063075047`](https://github.com/goodlooking3/AlABER-and-15.10.20206-2026-10-17/actions/runs/39063075047). كان `upload_artifacts=false`؛ خطوتا رفع Web/APK متخطيتين عمداً، لذا لا يوجد artifact APK أو Web مسلّم من هذا التشغيل.

## أعطال ومخاطر ظهرت ثم عولجت

1. أظهرت اختبارات النسخ أن دالة التحقق كانت تغلق اتصال SQLite قبل `VACUUM INTO`، ما سبب `database is not open`. نُقل إغلاق الاتصال إلى موقع الاستدعاء؛ نجحت بعدها الاختبارات المستهدفة ثم المجموعة الكاملة.
2. اختلف executable الفعلي لـFlutter Web (`dartvm` عبر Flutter wrapper) عن الاسم المتوقع. عُدلت المطابقة لتشمل executable/argv الفعليين بدلاً من تخفيف فحص الملكية.
3. أظهر الإيقاف أن Flutter قد يخرج قبل زوال listener التابع له بلحظات. أُضيفت مهلة انتظار محدودة لخروج PID ثم لخلو المنفذ؛ لا يرسل السكربت إشارة أخرى إذا تغيّرت الهوية. إذا بقي المنفذ بعد المهلة يُحفظ السجل ويُطلب فحص يدوي.
4. كشفت المراجعة المستقلة الأولى أن restore كان يسمح بدليل وجهة واسع الصلاحيات، كما أن `ss` الفاشل كان قد يُفسر كأن المنفذ خالٍ. عولج الأول بسياسة `private-directory.mjs` واختبارات للمجلد العام/symlink/الأب المشترك، وعولج الثاني بحالة unknown fail-closed واختبار regression.
5. كشفت مراجعة تشغيلية لاحقة أن تنظيف الاختبار يستخدم `kill` مباشرة وأن فرع PID المتقادم لا يثبت خلو المنفذ قبل حذف السجل. أصبح cleanup يستخدم `pidfd` وstart-time، ويختبر `dev-up` خلو المنفذ قبل حذف السجل. أكدت مراجعتان ساكنتان لاحقتان عدم بقاء مانع Critical/High في النطاقات المفحوصة.
6. تعثر سابق في import retention ومطابقة Flutter وقراءة start-time عولج قبل البوابة الأخيرة؛ النتيجة المسجلة أعلاه هي إعادة تشغيل ناجحة على الكود المنشور، لا إخفاء للمحاولات الفاشلة.

## ما بقي محجوباً أو غير منفذ

- البيئة التشغيلية هنا Linux وتعتمد إدارة العملية على `/proc` و`ss` و`flock` و`pidfd`; لا ادعاء توافق مع macOS/Windows أو kernels لا توفر pidfd. إذا بقي descendant أو listener بعد المهلة، يتركه السكربت دون إشارة غير مثبتة ويحتاج تدخل مشغل.
- فحوص المسارات/الملفات تقلل مخاطر symlink والتبديل، لكنها لا تحول تشغيل قاعدة محلية مشتركة بين عمليات للمستخدم نفسه إلى عزل ضد عملية خبيثة تملك صلاحيات المستخدم نفسه.
- لا توجد جدولة نسخ إلى تخزين خارج الجهاز، KMS/تدوير مفاتيح، تنبيه امتلاء قرص، RPO/RTO أو restore drill على Staging؛ هذه تتطلب بيئة وأسراراً وقرار تشغيل من المالك.
- لا تغيير على `API_BASE_URL` إلى `10.0.2.2` أو LAN/TLS؛ لا Offline write/outbox؛ هذه تتطلب عقد شبكة وخصوصية/احتفاظ. غياب Android SDK/adb/AVD يمنع device smoke محلياً، وCI build لا يساوي APK موقعاً أو اختبار جهاز.
- قاعدة المحاكاة المفحوصة لا تحتوي فواتير/دفعات أعمال. لذلك لا يمكن إحصاء ذمم أو دفعات إنتاجية غير مدفوعة؛ يلزم مصدر بيانات فعلي مصرح به. لم تُضف بيانات مصطنعة.
- لا توجد نسبة كلية موثوقة 95% أو 100%. نجاح الاختبارات لا يثبت إطلاقاً إنتاجياً، ولا Staging أو مراجعة اختراق كاملة.

## الملفات المتأثرة

`server/scripts/private-directory.mjs`, `server/scripts/backup-crypto.mjs`, `server/scripts/backup-sqlite.mjs`, `server/scripts/backup-retain.mjs`, `server/scripts/restore-sqlite.mjs`, `server/test/backup.test.mjs`, `server/test/backup-retain.test.mjs`, `server/test/restore.test.mjs`, `server/package.json`, `scripts/dev-process.sh`, `scripts/dev-signal.py`, `scripts/dev-up.sh`, `scripts/dev-down.sh`, `scripts/dev-status.sh`, `scripts/test-dev-process.sh`, `.github/workflows/quality.yml`, `docs/sqlite-backup-restore.md`, وهذا التقرير وسجلات `PROGRESS.md`, `TODO.md`, `docs/phase-execution-plan-2026-10-17.md` و`docs/phase0-preview-report-2026-10-17.md`.

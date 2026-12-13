# تدقيق خط الأساس الموحد — 2026-10-24

## القرار المعماري

اعتماد تطبيق Flutter واحد يضم المتجر/العميل والإدارة بحسب الدور، مع قاعدة SQLite محلية وخادم API/SQLite رئيسي. التوسع إلى تعدد الأجهزة مؤجل حتى اكتمال المصدر واعتماد المزامنة.

## تغييرات خط الأساس

يُبنى التطبيق عبر مسار Flutter واحد ومعرّف Android `com.alaber.app`. إدارة المستخدمين محمية بصلاحية الشركة ضمن نطاق محدد أو بصفة owner محلي. فتح SQLite يحافظ على الأسعار المحلية. كما يفشل تاريخ migrations مغلقاً عند أي فجوة حتى لا يُعاد تطبيق SQL قديم هدّام. مسار النسخ الافتراضي يستخدم retention ومفتاحاً مشفراً خارج بيئات التطوير/الاختبار.

## أدلة محلية ناجحة

`server/npm test` نجح **185/185**؛ `npm run lint` نجح؛ `npm audit --audit-level=high` وجد صفر ثغرات؛ اختبارات release/artifact نجحت **12/12**؛ فحص server artifact مر على **467** مدخلاً دون payload ممنوع؛ process ownership tests نجحت؛ وفحص حجم الملفات نجح مع 11 تحذيراً فقط عن ملفات بين 450–499 سطراً.

## قيد بيئة Flutter/Android

حزمة Flutter 3.47.7 stable المحددة من manifest الرسمي تضم Dart host `x64`، بينما المضيف الحالي `aarch64`؛ وتأكد ذلك من الملف التنفيذي الذي فشل تشغيله بـ`Exec format error`.[1] ملاحظات Flutter 3.47 تسجل إضافة `gen_snapshot` لـLinux ARM64 host ثم revert للتغيير.[2] ملفات Android API 36 وbuild-tools وNDK/CMake موجودة، لكن المكونات التنفيذية المجلوبة تشمل أدوات Linux x86_64. لا يوجد `/dev/kvm`، ولم تُثبت حزمة emulator أو يُنشأ AVD؛ توثيق Android يوضح اعتماد التسريع في Linux على KVM وأن غيابه يبطئ المحاكاة.[3]

بناءً عليه، لا يوجد Flutter analyze/test/Web/APK أو emulator smoke محلي. بوابات التطبيق يجب أن تعمل على Linux x64 runner أو جهاز مناسب. لا تُسجل هذه البوابة ناجحة قبل ظهور نتائج SHA محدد.

## حدود offline/server

يحتوي التطبيق قاعدة SQLite محلية وcache وentity records وoutbox ومحرك sync، لكن هذا لا يثبت عمل كل معاملات الكتالوج والسلة والطلبات والمخزون والشراء والحسابات/الضرائب والبنوك/المحافظ والإشعارات دون شبكة. كما أن NestJS الحالي خدمة منفصلة عن APK؛ لم يثبت أن الخادم مضمّن داخل Android أو أن server-mode الرئيسي جاهز. يلزم قبول لكل وحدة قبل وصف النظام بأنه 100% offline أو server-ready.

## قرار الجاهزية

**Go لاستكمال التطوير:** نعم؛ بوابات الخادم وسلامة البيانات والنسخ ومسار التطبيق الواحد ناجحة محلياً. **Go للدمج:** لا بعد؛ Flutter gates وCI على SHA مرشح لم ينجحا بعد. **Go للإنتاج:** لا؛ يلزم offline/sync acceptance، staging/security/KMS، backup/restore drill، توقيع Android، قبول الأجهزة والموافقات المالية/الضريبية.

## خطة الإغلاق

1. تشغيل Flutter analyze/tests/coverage/Web/APK/artifact checks على runner Linux x64 وحفظ SHA وروابط الوظائف.
2. دمج المصدر الموحد في الفرع الرئيسي بعد نجاح CI ومراجعة الفروقات.
3. نقل لقطة source مستقلة إلى مستودع خاص جديد بفرع `main` واحد بعد اعتماد خط الأساس.
4. إغلاق فجوات offline/server/sync والقبول الخارجي؛ تبقى الأجهزة الطرفية مؤجلة حتى اكتمال المصدر.

## المراجع

[1]: https://storage.googleapis.com/flutter_infra_release/releases/releases_linux.json "Flutter official Linux release metadata"
[2]: https://docs.flutter.dev/release/release-notes/release-notes-3.47.0 "Flutter 3.47.0 official release notes"
[3]: https://developer.android.com/studio/run/emulator-acceleration "Android Emulator acceleration requirements"

# AlABER

منصة أعمال وبيع وإدارة موحدة. المصدر عبارة عن **تطبيق Flutter واحد** يضم واجهات المتجر والطلبات والإدارة، وتُعرض الشاشات وفق هوية المستخدم وصلاحياته ونطاق الشركة.

## البنية الحالية

- `app/`: تطبيق Flutter يبدأ من `app/lib/main.dart`، ومعرّف Android `com.alaber.app`.
- `server/`: API وخدمات NestJS/TypeScript وقاعدة SQLite عند تشغيل الخدمة.
- `app/`: قاعدة SQLite محلية دائمة وcache وoutbox وسجلات كيانات ومزامنة. يتواصل التطبيق مع API عند توافر الشبكة.
- `docs/`: العقود، خطة العمل، سجل فجوات الإغلاق، وأدلة الاختبار.

وجود SQLite محلية وoutbox لا يثبت بعد أن كل وحدة أعمال تعمل بالكامل بلا شبكة، ولا يعني أن الخادم مضمّن داخل APK. `offline-first` ما يزال بحاجة إلى قبول لكل تدفق أعمال. ويبقى تعدد الأجهزة مؤجلاً حتى اكتمال المصدر الرئيسي وعقد المزامنة.

## بيئة البناء

إصدارات المشروع المثبتة: Flutter 3.47.7 stable، Dart 3.13.5، JDK 21، Android API/compile/target 36، والحد الأدنى Android API 24. بيئة Sandbox الحالية `aarch64` بينما Flutter archive الرسمي الذي حدده manifest يضم Dart host `x64`، كما أن NDK/CMake المجلوبين x86_64؛ لذلك تعذر تشغيل Flutter محلياً بـ`Exec format error`. ملفات Android SDK نُزلت، لكن emulator غير مثبت و`/dev/kvm` غير موجود. يلزم تشغيل بوابات Flutter/Android على runner Linux x64 مناسب، أو اختيار جهاز بناء x64/KVM قبل إعلان اكتمالها. التفاصيل والمراجع في [تدقيق خط الأساس](docs/CODE-BASELINE-AUDIT-2026-10-24-ar.md).

## فحوص التطوير

من `server/`:

```bash
npm ci --no-audit --no-fund
npm run lint
npm test
```

على host متوافق مع Flutter، من `app/`:

```bash
flutter pub get
flutter analyze --no-fatal-infos
flutter test --coverage
flutter build web --release
flutter build apk --release --split-per-abi
```

معاينات APK موقعة بـdebug لا تصلح للنشر. إنتاج Android يتطلب بيئة `production` المحمية ومفتاح توقيع مصرحاً به وقائمة API allowlist.

## النسخ الاحتياطي

المسار المعتمد `npm run db:backup` ويستخدم retention؛ خارج `development` و`test` يجب توفير `BACKUP_ENCRYPTION_KEY_FILE` ذي صلاحية ملف مقيدة. النسخ plaintext محصورة بخيار التطوير/الاختبار الصريح `npm run db:backup:local` ولا تصلح للإنتاج.

## الحالة

الخط الحالي صالح لاستكمال التطوير، وليس إعلان جاهزية دمج أو إنتاج. راجع [سجل فجوات الإغلاق وخطة القبول](docs/CLOSURE-TASK-REGISTER-2026-10-24-ar.md) و[جرد خط الأساس](docs/CODE-BASELINE-AUDIT-2026-10-24-ar.md). لا يُعلن Go للإنتاج قبل نجاح Flutter/Android وCI على SHA واحد، واستكمال قبول offline/sync وبيئة staging والأمن والنسخ والاستعادة والتوقيع.

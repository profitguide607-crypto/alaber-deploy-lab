# برومبت ملزم للبناء والإصدار — v21

أنت مسؤول الإصدار للمستودع الحالي، لا تعيد إنشاء التطبيق ولا تغيّر تصميم الكتالوج.
اقرأ V21_EXECUTION_PLAN.md وسجل الاستمرارية قبل التنفيذ. لا تعتبر blocked ناجحاً.
لا تبن Android في بيئة لا تتسع؛ لا تستبدل التوقيع الحقيقي بمفتاح debug لإصدار إنتاجي.

## البيئة
Flutter المستقر المطابق لـ app/pubspec.lock؛ خزّن flutter --version وdart --version في سجل البناء.
Node.js 22 فأحدث يدعم node:sqlite لاختبارات server، Java 17 وفق Gradle الحالي، Android SDK/NDK طبق ملفات Gradle؛ لا تخمّن الإصدارات.
السورس يحوي app/android. Linux: افحص app/linux أولاً؛ إن غاب scaffolding أنشئ منصة linux فقط في فرع بناء مستقل مع flutter create --platforms=linux . ثم راجع diff قبل الدمج. أدوات Linux: clang، cmake، ninja-build، pkg-config، libgtk-3-dev، liblzma-dev.

## بوابات لا تُتجاوز
1. git status --porcelain فارغ؛ git ls-remote origin refs/heads/main يساوي git rev-parse HEAD.
2. python3 scripts/check-line-limits.py؛ >=450 تحذير، >=500 منع.
3. cd app && flutter pub get && flutter analyze --no-fatal-infos && flutter test --reporter expanded.
4. cd server && npm ci && npm test. لا تستخدم بيانات/أسرار إنتاج في الاختبار.
5. افحص ملف app/android/app/build.gradle.kts أو الملف الموجود فعلياً ومتطلبات SDK والتوقيع؛ لا تغيّر applicationId دون مبرر.
6. بناء اختبار Android بالتهيئة المناسبة ثم تثبيت فعلي واختبار متجر→سلة→طلب→اعتماد→تجهيز→شحن→تسليم→تحصيل؛ قارن القيد والرصيد والمخزون.
7. اختبر الروابط الخارجية على جهاز مع التطبيق وبدونه. أضف allowlist queries/LSApplicationQueriesSchemes وفق مخططات التطبيقات المعتمدة فعلياً؛ لا تدّع أن URL مخترع يعمل.
8. اختبر RTL و390/412/768/1440px، لوحة المفاتيح، الصور/الفيديو، التمرير، ±/حذف، صلاحيات ورفض عابر للشركات، مراجعة دفعات مكررة ورفض زائد عن الرصيد، الطباعة وحفظ الصفحة الأولى PNG.
9. التقارير متعددة العملات وتزامن القيود والرد المالي المحلي ما زالت blocked؛ أغلقها باختبارات قبل إنتاج مالي حقيقي.

## أوامر البناء النهائية بعد نجاح البوابات
من app: flutter build apk --release أو flutter build appbundle --release وفق خطة الإصدار والتوقيع.
Linux: flutter build linux --release بعد تجهيز المنصة والاعتماديات.
Web: flutter build web --release --base-href / --no-web-resources-cdn --pwa-strategy=none --dart-define=BUILD_TAG=v21 --dart-define=SOURCE_COMMIT=<HEAD>.
DEMO_SEED يجب أن يكون false للإنتاج. البذرة التجريبية الخارجية لا تُدفع إلى Git. API_BASE_URL يجب أن يكون عنوان HTTPS لخادم معتمد؛ نطاق example.invalid ليس خادماً صالحاً للإنتاج.
أي مخرجات HTML: dir='rtl' وخط Noto Sans Arabic مع Noto Sans Hebrew عند الحاجة.

## تسليم مطلوب
سجل أوامر exit codes + بصمات SHA256 + SHA المصدر + إعدادات بلا أسرار + صور النقر الحقيقي + قائمة blocked صريحة. لا تقل جاهز إنتاج 10/10 ما لم تمر كل البوابات. لا ترفع .env أو ملفات التوقيع أو token أو seed إلى Git.

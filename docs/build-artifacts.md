# بناء نسخ التجربة

## من GitHub Actions

تمت إضافة workflow باسم **Flutter Build** في `.github/workflows/flutter-build.yml`.

- يعمل تلقائياً عند دفع تغييرات `app/**` إلى `develop`.
- يمكن تشغيله يدويًا من GitHub Actions.
- يقبل `api_base_url` اختياريًا، ويجب أن ينتهي بـ`/v1`.
- يشغل `flutter analyze` و`flutter test --coverage`.
- يبني Web release.
- يبني APK release مقسمًا حسب ABI.
- يحفظ `alaber-web` و`alaber-apk` كـworkflow artifacts.

عنوان API الافتراضي في التطبيق هو `https://alaberph.com/v1`؛ لا تستخدمه لنسخة اختبار إلا بعد تقرير أن الاتصال بالإنتاج مقصود. عند بناء تجربة Online على جهاز يجب استخدام عنوان HTTPS معتمد لخادم Staging، وليس المثال التالي ما لم يكن قد أُعد فعلياً:

```text
https://staging.example.com/v1
```

## APK محلي Offline فقط — `armeabi-v7a`

لنسخة اختبار محلية بالكامل استخدم workflow اليدوي **Android Local Offline v7a**. يشغّل Flutter 3.47.7 و`flutter analyze` والاختبارات، ثم يختبر حاجز الشبكة مع `LOCAL_OFFLINE_REVIEW=true` ويبني APK Release واحداً بمعمارية `android-arm` فقط. يتحقق workflow من وجود `lib/armeabi-v7a/libapp.so` ومن غياب مكتبات ABI الأخرى قبل رفع artifact `alaber-android-local-offline-v7a`.

يبني هذا المسار على `LOCAL_OFFLINE_REVIEW=true` و`ALABER_OFFLINE_REVIEW=true`: يبدأ Offline، ويستخدم loopback `127.0.0.1` بدلاً من API خارجي، ويرفض Dio الطلبات حتى إذا فُعّل Online من الإعدادات أو استُخدم مسار دخول Online الاستثنائي، ويعطّل فتح WhatsApp الخارجي. يُنشئ وضع المراجعة مديراً محلياً مؤقتاً ويطلب تغيير كلمة مروره بعد الدخول؛ لا يُعد ذلك تهيئة تشغيلية مكتملة أو بيانات أعمال demo.

هذا APK تجريبي Release موقّع بمفتاح debug لأن إعداد توقيع الإنتاج غير متاح؛ لا يُسوّق كإصدار إنتاجي ولا كدليل على تجربة جهاز حقيقي. بعد تنزيله، ثبّته على هاتف ARMv7 واختبر الدخول المحلي وإنشاء البيانات وبقاءها بعد إغلاق التطبيق، مع إيقاف الشبكة للتحقق العملي.

## لماذا لم يُنتج APK داخل Sandbox؟

لا يحتوي Sandbox الحالي على Flutter أو Dart أو Android SDK. لذلك لم يتم الادعاء ببناء APK محليًا. البناء الموثوق يتم عبر workflow أعلاه، أو على جهاز تطوير يحتوي Flutter SDK وAndroid SDK.

## معيار القبول

نجاح workflow يثبت البناء والاختبارات الآلية فقط. لا يثبت وحده:

- التشغيل التفاعلي داخل Web.
- SQLite Wasm/IndexedDB في المتصفح الحقيقي.
- RTL/LTR وقارئ الشاشة والشبكة البطيئة.
- عمل APK على جهاز حقيقي.
- تكامل API مع Staging.
- جاهزية الإنتاج.

بعد تنزيل artifact يجب تشغيل Smoke Test على Web وAPK باستخدام API Staging، ثم تسجيل النتيجة في `PROGRESS.md` قبل إغلاق مرحلة الإصدار.

## تحقق Sandbox بتاريخ 2026-10-16

تم تشغيل Flutter 3.47.7 / Dart 3.13.5 محليًا. نجح `flutter analyze`، ونجحت اختبارات Flutter **23/23**، ونجح `flutter build web --release` مع عنوان API العام التجريبي. كما نجح GitHub Actions في `Build Web` و`Build Android APKs`، لكن رفع الـartifacts فشل بسبب امتلاء حصة تخزين GitHub Actions، وليس بسبب فشل البناء. لذلك رابط Web التجريبي الحالي صالح، أما APK فيحتاج تنزيل artifact بعد تحرير الحصة أو إعادة البناء على جهاز Android/CI ذي مساحة artifacts.

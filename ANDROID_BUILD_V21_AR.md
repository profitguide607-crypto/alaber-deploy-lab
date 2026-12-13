# مصدر Android v21

تم تضمين منصة Android وMainActivity الأصلية الخاصة بموصل تطبيقات الدفع، وGradle wrapper. لا توجد مفاتيح توقيع أو local.properties ولا بيانات تجريبية في Git.
**لم يُبن APK في هذه الدفعة.** المصدر مهيأ للمحاولة في بيئة Android؛ جاهزية التثبيت لا تُثبت إلا بعد نجاح Gradle والتثبيت الفعلي.

## البيئة المرجعية
- Flutter 3.47.8 stable / Dart 3.13.7، وفق بيئة بناء الويب.
- Gradle 9.3.1 / Android Gradle Plugin 9.1.0 وفق ملفات المشروع.
- Android SDK/NDK مطابقان لقيم Flutter، JDK متوافق مع Gradle/AGP (راجع flutter doctor -v).
- تنزيل الاعتماديات يتطلب الإنترنت؛ RAM موصى بها 8GB أو أكثر.

## البناء التجريبي المحلي
من جذر المصدر:
```sh
cd app
flutter doctor -v
flutter pub get
flutter analyze --no-fatal-infos
flutter test --concurrency=2
flutter build apk --release --build-name=1.0.21 --build-number=21 --dart-define=BUILD_TAG=v21 --dart-define=LOCAL_OFFLINE_REVIEW=true --dart-define=DEMO_SEED=false
```
يستعمل بناء المعاينة توقيع debug فقط. لا يُرفع إلى المتجر كإصدار إنتاجي. أدخل بيانات التجربة من الشاشات أو من ملف خارجي بعد البناء؛ لا تضمّنها في المصدر.

## الإنتاج
اضبط API_BASE_URL على خادم HTTPS حقيقي، DEMO_SEED=false، ولا تُفعّل LOCAL_OFFLINE_REVIEW. اضبط ALABER_PRODUCTION_RELEASE=true مع ALABER_ANDROID_KEYSTORE_FILE وALABER_ANDROID_KEYSTORE_PASSWORD وALABER_ANDROID_KEY_ALIAS وALABER_ANDROID_KEY_PASSWORD عبر بيئة آمنة. لا تحفظ القيم في Git.
راجع BUILD_AND_RELEASE_PROMPT_AR.md والفجوات المحجوبة في V21_CLOSURE_LOG.md قبل أي نشر إنتاجي.
